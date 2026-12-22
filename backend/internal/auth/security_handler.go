package auth

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"net/http"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/heisenberg-os/backend/internal/mail"
	"github.com/heisenberg-os/backend/internal/metrics"
	"github.com/heisenberg-os/backend/internal/models"
	"github.com/heisenberg-os/backend/internal/ratelimit"
	"github.com/heisenberg-os/backend/pkg/response"
)

// present fills in the fields of user that depend on this server rather than on the row.
func (h *Handler) present(c *gin.Context, user *models.User) *models.User {
	user.EmailUnverified = h.mailer != nil && user.EmailVerifiedAt == nil
	if user.TwoFactorEnabledAt != nil {
		left, err := recoveryCodesLeft(c.Request.Context(), user.ID)
		if err != nil {
			slog.ErrorContext(c.Request.Context(), "could not count the recovery codes", "error", err)
		}
		user.RecoveryCodesLeft = left
	}
	return user
}

// allow answers 429 and returns false when the player used up a limiter.
func allow(c *gin.Context, l *ratelimit.Limiter, userID uint, message string) bool {
	d := l.Allow(c.Request.Context(), strconv.FormatUint(uint64(userID), 10))
	if d.Allowed {
		return true
	}
	c.Header("Retry-After", strconv.Itoa(max(1, int(math.Ceil(d.RetryAfter.Seconds())))))
	response.Fail(c, http.StatusTooManyRequests,
		fmt.Sprintf("%s - try again in %d min", message, max(1, int(math.Ceil(d.RetryAfter.Minutes())))))
	return false
}

// ------------------------------------------------------------ email verification

// sendVerification emails the player a link, without making the request wait for the mail server.
func (h *Handler) sendVerification(c *gin.Context, user *models.User) {
	if h.mailer == nil {
		return
	}
	token, err := issueAction([]byte(h.cfg.JWTSecret), purposeVerifyEmail,
		actionClaims{UserID: user.ID, Email: user.Email}, VerifyTTL, time.Now())
	if err != nil {
		slog.ErrorContext(c.Request.Context(), "could not sign a verification link", "error", err)
		return
	}
	message := mail.Message{
		To:      user.Email,
		Subject: "Verify your email for Heisenberg OS",
		Text: fmt.Sprintf(`Hello %s,

open this link within %d hours to verify the email address of your Heisenberg OS account:

%s

If you did not create an account, ignore this email.
`, user.Alias, int(VerifyTTL.Hours()), h.cfg.PublicWebURL+"/verify-email#token="+token),
	}
	ctx, userID := context.WithoutCancel(c.Request.Context()), user.ID
	go func() {
		err := h.mailer.Send(ctx, message)
		metrics.Mail("verify_email", err)
		if err != nil {
			slog.ErrorContext(ctx, "verification email failed", "error", err, "user_id", userID)
		}
	}()
}

func (h *Handler) verifyEmail(c *gin.Context) {
	var req struct {
		Token string `json:"token" binding:"required,max=2000"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	err := VerifyEmail(c.Request.Context(), []byte(h.cfg.JWTSecret), req.Token, time.Now())
	switch {
	case errors.Is(err, ErrVerifyInvalid):
		response.Fail(c, http.StatusBadRequest, err.Error())
	case err != nil:
		slog.ErrorContext(c.Request.Context(), "email verification failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not verify the email address")
	default:
		metrics.Event(metrics.EventEmailVerified)
		response.OK(c, http.StatusOK, "Email verified. We know where to find you.", nil)
	}
}

func (h *Handler) resendVerification(c *gin.Context) {
	if h.mailer == nil {
		response.Fail(c, http.StatusServiceUnavailable, "this server cannot send email")
		return
	}
	user, err := GetUser(c.GetUint(UserIDKey))
	if err != nil {
		slog.ErrorContext(c.Request.Context(), "resending the verification failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not send the email")
		return
	}
	if user.EmailVerifiedAt != nil {
		response.Fail(c, http.StatusConflict, "your email address is already verified")
		return
	}
	if !allow(c, h.resends, user.ID, "too many emails") {
		return
	}
	h.sendVerification(c, user)
	response.OK(c, http.StatusAccepted, "A new link is on its way", nil)
}

// RequireVerifiedEmail answers 403 to players who have not verified their email address.
func RequireVerifiedEmail(c *gin.Context) {
	user, err := GetUser(c.GetUint(UserIDKey))
	if err != nil {
		slog.ErrorContext(c.Request.Context(), "email check failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not check your account")
		c.Abort()
		return
	}
	if user.EmailVerifiedAt == nil {
		response.Fail(c, http.StatusForbidden, "verify your email address first")
		c.Abort()
		return
	}
	c.Next()
}

// ------------------------------------------------------------ two-factor sign-in

// challenge answers a correct password of a player with two-factor sign-in. The token in it only
// allows entering a code.
func (h *Handler) challenge(c *gin.Context, user *models.User) {
	token, err := issueAction([]byte(h.cfg.JWTSecret), purposeTwoFactor,
		actionClaims{UserID: user.ID, Version: user.TokenVersion}, ChallengeTTL, time.Now())
	if err != nil {
		slog.ErrorContext(c.Request.Context(), "could not sign a challenge", "error", err)
		response.Fail(c, http.StatusInternalServerError, "login failed")
		return
	}
	response.OK(c, http.StatusOK, "Who else knows about this?", gin.H{"two_factor_required": true, "challenge": token})
}

func (h *Handler) finishLogin(c *gin.Context) {
	var req struct {
		Challenge string `json:"challenge" binding:"required,max=2000"`
		Code      string `json:"code" binding:"required,max=40"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	claims, err := parseAction([]byte(h.cfg.JWTSecret), purposeTwoFactor, req.Challenge, time.Now())
	if err != nil {
		response.Fail(c, http.StatusUnauthorized, ErrChallengeInvalid.Error())
		return
	}
	if !allow(c, h.codes, claims.UserID, "too many codes") {
		return
	}
	user, err := FinishLogin(c.Request.Context(), h.cfg.TwoFactorSecretKey(), claims.UserID, claims.Version, req.Code, time.Now())
	switch {
	case errors.Is(err, ErrWrongCode):
		metrics.Event(metrics.EventWrongCode)
		// Not 401: the first step still stands, and the client should ask for another code.
		response.Fail(c, http.StatusForbidden, err.Error())
	case errors.Is(err, ErrChallengeInvalid):
		response.Fail(c, http.StatusUnauthorized, err.Error())
	case err != nil:
		slog.ErrorContext(c.Request.Context(), "two-factor login failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "login failed")
	default:
		h.startSession(c, user, "I am the one who knocks")
	}
}

// failTwoFactor maps the errors of the two-factor settings to answers.
func failTwoFactor(c *gin.Context, err error) {
	switch {
	case errors.Is(err, ErrWrongPassword):
		response.Fail(c, http.StatusForbidden, "the password is wrong")
	case errors.Is(err, ErrWrongCode):
		metrics.Event(metrics.EventWrongCode)
		response.Fail(c, http.StatusForbidden, err.Error())
	case errors.Is(err, ErrTwoFactorEnabled), errors.Is(err, ErrTwoFactorDisabled), errors.Is(err, ErrTwoFactorNotSetUp):
		response.Fail(c, http.StatusConflict, err.Error())
	default:
		slog.ErrorContext(c.Request.Context(), "two-factor settings failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not change two-factor sign-in")
	}
}

func (h *Handler) startTwoFactor(c *gin.Context) {
	var req struct {
		Password string `json:"password" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	secret, uri, err := StartTwoFactor(c.Request.Context(), h.cfg.TwoFactorSecretKey(), c.GetUint(UserIDKey), req.Password)
	if err != nil {
		failTwoFactor(c, err)
		return
	}
	response.OK(c, http.StatusOK, "Scan it, then prove it", gin.H{"secret": secret, "otpauth_url": uri})
}

func (h *Handler) enableTwoFactor(c *gin.Context) {
	var req struct {
		Code string `json:"code" binding:"required,max=40"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	userID := c.GetUint(UserIDKey)
	if !allow(c, h.codes, userID, "too many codes") {
		return
	}
	codes, err := EnableTwoFactor(c.Request.Context(), h.cfg.TwoFactorSecretKey(), userID, req.Code, time.Now())
	if err != nil {
		failTwoFactor(c, err)
		return
	}
	metrics.Event(metrics.EventTwoFactorOn)
	response.OK(c, http.StatusOK, "Two locks on the lab door", gin.H{"recovery_codes": codes})
}

func (h *Handler) disableTwoFactor(c *gin.Context) {
	var req struct {
		Password string `json:"password" binding:"required"`
		Code     string `json:"code" binding:"required,max=40"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	userID := c.GetUint(UserIDKey)
	if !allow(c, h.codes, userID, "too many codes") {
		return
	}
	user, err := DisableTwoFactor(c.Request.Context(), h.cfg.TwoFactorSecretKey(), userID, req.Password, req.Code, time.Now())
	if err != nil {
		failTwoFactor(c, err)
		return
	}
	metrics.Event(metrics.EventTwoFactorOff)
	response.OK(c, http.StatusOK, "One lock less", h.present(c, user))
}
