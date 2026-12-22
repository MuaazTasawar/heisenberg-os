package auth

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/heisenberg-os/backend/internal/config"
	"github.com/heisenberg-os/backend/internal/mail"
	"github.com/heisenberg-os/backend/internal/metrics"
	"github.com/heisenberg-os/backend/internal/models"
	"github.com/heisenberg-os/backend/internal/ratelimit"
	"github.com/heisenberg-os/backend/pkg/response"
)

type Handler struct {
	cfg    *config.Config
	mailer mail.Sender // nil when no mail server is configured
	// codes stops guessing of two-factor codes, resends stops flooding a mailbox. Both count per
	// player, so changing IP addresses does not help.
	codes   *ratelimit.Limiter
	resends *ratelimit.Limiter
}

// NewHandler builds the account routes. mailer sends password-reset and verification links; without
// one, the routes that need it answer 503.
func NewHandler(cfg *config.Config, mailer mail.Sender) *Handler {
	return &Handler{
		cfg:     cfg,
		mailer:  mailer,
		codes:   ratelimit.New("two-factor", 5, 15*time.Minute),
		resends: ratelimit.New("verify-email", 3, time.Hour),
	}
}

// Public registers the routes that need no login. limiter throttles register and login;
// logout is harmless, so a throttled client can always still sign out.
func (h *Handler) Public(rg *gin.RouterGroup, limiter gin.HandlerFunc) {
	g := rg.Group("/auth", limiter)
	g.POST("/register", h.register)
	g.POST("/login", h.login)
	g.POST("/login/2fa", h.finishLogin)
	g.POST("/verify-email", h.verifyEmail)
	g.POST("/password-reset", h.requestReset)
	g.POST("/password-reset/confirm", h.confirmReset)
	rg.POST("/auth/logout", h.logout)
}

// Protected registers the routes that need a valid token. limiter throttles the password change,
// which would otherwise let a stolen session guess the password.
func (h *Handler) Protected(rg *gin.RouterGroup, limiter gin.HandlerFunc) {
	rg.GET("/auth/me", h.me)
	rg.PATCH("/auth/me", h.updatePreferences)
	rg.POST("/auth/logout-all", h.logoutAll)
	rg.POST("/auth/password", limiter, h.changePassword)
	rg.POST("/auth/verify-email/resend", limiter, h.resendVerification)
	rg.POST("/auth/2fa/setup", limiter, h.startTwoFactor)
	rg.POST("/auth/2fa/enable", limiter, h.enableTwoFactor)
	rg.POST("/auth/2fa/disable", limiter, h.disableTwoFactor)
	rg.GET("/auth/account/export", h.exportAccount)
	rg.DELETE("/auth/account", limiter, h.deleteAccount)
}

func (h *Handler) register(c *gin.Context) {
	var req struct {
		Username string `json:"username"`
		Email    string `json:"email"`
		Password string `json:"password"`
		Alias    string `json:"alias"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	in := RegisterInput{Username: req.Username, Email: req.Email, Password: req.Password, Alias: req.Alias}
	if problems := in.Validate(); len(problems) > 0 {
		response.Fail(c, http.StatusBadRequest, strings.Join(problems, "; "))
		return
	}
	user, err := Register(in)
	switch {
	case errors.Is(err, ErrUserExists):
		response.Fail(c, http.StatusConflict, ErrUserExists.Error())
	case err != nil:
		slog.ErrorContext(c.Request.Context(), "register failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not create the account")
	default:
		metrics.Event(metrics.EventRegistered)
		h.sendVerification(c, user)
		response.OK(c, http.StatusCreated, "Say my name", h.present(c, user))
	}
}

func (h *Handler) login(c *gin.Context) {
	var req struct {
		Email    string `json:"email" binding:"required"`
		Password string `json:"password" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	user, err := Login(req.Email, req.Password)
	if errors.Is(err, ErrInvalidCredentials) {
		response.Fail(c, http.StatusUnauthorized, ErrInvalidCredentials.Error())
		return
	}
	if err != nil {
		slog.ErrorContext(c.Request.Context(), "login failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "login failed")
		return
	}
	if user.TwoFactorEnabledAt != nil {
		h.challenge(c, user)
		return
	}
	h.startSession(c, user, "I am the one who knocks")
}

// startSession issues a token for user, sets it as the session cookie and answers with it.
// Browsers use the httpOnly cookie (invisible to scripts); mobile apps use the token from the
// body as a Bearer header.
func (h *Handler) startSession(c *gin.Context, user *models.User, message string) {
	now := time.Now()
	token, err := IssueToken([]byte(h.cfg.JWTSecret), user.ID, user.TokenVersion, h.cfg.JWTTTL, now)
	if err != nil {
		slog.ErrorContext(c.Request.Context(), "could not sign a token", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not start a session")
		return
	}
	http.SetCookie(c.Writer, &http.Cookie{
		Name:     CookieName,
		Value:    token,
		Path:     "/",
		MaxAge:   int(h.cfg.JWTTTL.Seconds()),
		Expires:  now.Add(h.cfg.JWTTTL),
		HttpOnly: true,
		Secure:   h.cfg.CookieSecure,
		SameSite: http.SameSiteLaxMode,
	})
	response.OK(c, http.StatusOK, message, gin.H{
		"token":      token,
		"expires_at": now.Add(h.cfg.JWTTTL).UTC(),
		"user":       h.present(c, user),
	})
}

func (h *Handler) logout(c *gin.Context) {
	h.clearCookie(c)
	response.OK(c, http.StatusOK, "Walk away", nil)
}

func (h *Handler) clearCookie(c *gin.Context) {
	http.SetCookie(c.Writer, &http.Cookie{
		Name:     CookieName,
		Value:    "",
		Path:     "/",
		MaxAge:   -1,
		Expires:  time.Unix(0, 0),
		HttpOnly: true,
		Secure:   h.cfg.CookieSecure,
		SameSite: http.SameSiteLaxMode,
	})
}

// logoutAll ends every session of the player, this one included.
func (h *Handler) logoutAll(c *gin.Context) {
	if err := RevokeSessions(c.GetUint(UserIDKey)); err != nil {
		slog.ErrorContext(c.Request.Context(), "sign out everywhere failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not sign out everywhere")
		return
	}
	h.clearCookie(c)
	response.OK(c, http.StatusOK, "Every burner phone is in the river", nil)
}

// changePassword ends every other session and answers with a new one for this client.
func (h *Handler) changePassword(c *gin.Context) {
	var req struct {
		CurrentPassword string `json:"current_password" binding:"required"`
		NewPassword     string `json:"new_password" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	if problem := passwordProblem("new password", req.NewPassword); problem != "" {
		response.Fail(c, http.StatusBadRequest, problem)
		return
	}
	user, err := ChangePassword(c.GetUint(UserIDKey), req.CurrentPassword, req.NewPassword)
	switch {
	case errors.Is(err, ErrWrongPassword):
		// Not 401: the session itself is fine, and clients treat 401 as "signed out".
		response.Fail(c, http.StatusForbidden, err.Error())
	case errors.Is(err, ErrSamePassword):
		response.Fail(c, http.StatusBadRequest, err.Error())
	case errors.Is(err, ErrAccountChanged):
		response.Fail(c, http.StatusConflict, err.Error())
	case err != nil:
		slog.ErrorContext(c.Request.Context(), "password change failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not change the password")
	default:
		h.startSession(c, user, "New combination, same safe")
	}
}

func (h *Handler) me(c *gin.Context) {
	user, err := GetUser(c.GetUint(UserIDKey))
	if errors.Is(err, ErrUserNotFound) {
		response.Fail(c, http.StatusUnauthorized, "this account no longer exists")
		return
	}
	if err != nil {
		slog.ErrorContext(c.Request.Context(), "me failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not load the account")
		return
	}
	response.OK(c, http.StatusOK, "Who are you?", h.present(c, user))
}

// requestReset emails a reset link. The answer is the same whether or not the email belongs to an
// account, and the email is sent after answering, so neither the text nor the timing tells.
func (h *Handler) requestReset(c *gin.Context) {
	if h.mailer == nil {
		response.Fail(c, http.StatusServiceUnavailable, "password reset by email is not available on this server")
		return
	}
	var req struct {
		Email string `json:"email" binding:"required,max=254"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	token, user, err := RequestPasswordReset(c.Request.Context(), req.Email, time.Now())
	if err != nil {
		slog.ErrorContext(c.Request.Context(), "password reset request failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not start the password reset")
		return
	}
	if token != "" {
		// Detached from the request, which ends right away, but keeping its request id for the logs.
		ctx := context.WithoutCancel(c.Request.Context())
		go h.sendResetEmail(ctx, user, token)
	}
	response.OK(c, http.StatusAccepted, "If that email has an account, a reset link is on its way", nil)
}

func (h *Handler) sendResetEmail(ctx context.Context, user *models.User, token string) {
	link := h.cfg.PublicWebURL + "/reset-password#token=" + token
	err := h.mailer.Send(ctx, mail.Message{
		To:      user.Email,
		Subject: "Reset your Heisenberg OS password",
		Text: fmt.Sprintf(`Hello %s,

someone asked to reset the password of your Heisenberg OS account. If it was you, open this link
within %d minutes and choose a new password:

%s

The link works once. Resetting signs you out on every device.

If it was not you, ignore this email: your password stays the same.
`, user.Alias, int(ResetTTL.Minutes()), link),
	})
	metrics.Mail("password_reset", err)
	if err != nil {
		slog.ErrorContext(ctx, "password reset email failed", "error", err, "user_id", user.ID)
	}
}

func (h *Handler) confirmReset(c *gin.Context) {
	var req struct {
		Token       string `json:"token" binding:"required"`
		NewPassword string `json:"new_password" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	if problem := passwordProblem("new password", req.NewPassword); problem != "" {
		response.Fail(c, http.StatusBadRequest, problem)
		return
	}
	err := ResetPassword(c.Request.Context(), req.Token, req.NewPassword, time.Now())
	switch {
	case errors.Is(err, ErrResetInvalid):
		response.Fail(c, http.StatusBadRequest, err.Error())
	case err != nil:
		slog.ErrorContext(c.Request.Context(), "password reset failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not reset the password")
	default:
		metrics.Event(metrics.EventPasswordReset)
		h.clearCookie(c)
		response.OK(c, http.StatusOK, "New combination, same safe. Sign in with it.", nil)
	}
}

func (h *Handler) updatePreferences(c *gin.Context) {
	var req struct {
		LeaderboardHidden *bool `json:"leaderboard_hidden" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	user, err := SetLeaderboardHidden(c.Request.Context(), c.GetUint(UserIDKey), *req.LeaderboardHidden)
	if err != nil {
		slog.ErrorContext(c.Request.Context(), "preferences failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not save the preferences")
		return
	}
	response.OK(c, http.StatusOK, "Preferences saved", h.present(c, user))
}

func (h *Handler) exportAccount(c *gin.Context) {
	export, err := ExportAccountData(c.Request.Context(), c.GetUint(UserIDKey), time.Now())
	if err != nil {
		slog.ErrorContext(c.Request.Context(), "export failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not export the account")
		return
	}
	c.Header("Cache-Control", "no-store")
	c.Header("Content-Disposition", `attachment; filename="heisenberg-os-export.json"`)
	response.OK(c, http.StatusOK, "Everything we have on you", export)
}

func (h *Handler) deleteAccount(c *gin.Context) {
	var req struct {
		Password string `json:"password" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BindError(c, err)
		return
	}
	err := DeleteAccount(c.Request.Context(), c.GetUint(UserIDKey), req.Password)
	switch {
	case errors.Is(err, ErrWrongPassword):
		response.Fail(c, http.StatusForbidden, "the password is wrong")
	case err != nil:
		slog.ErrorContext(c.Request.Context(), "account deletion failed", "error", err)
		response.Fail(c, http.StatusInternalServerError, "could not delete the account")
	default:
		metrics.Event(metrics.EventAccountDeleted)
		h.clearCookie(c)
		response.OK(c, http.StatusOK, "Gone. Like you were never here.", nil)
	}
}
