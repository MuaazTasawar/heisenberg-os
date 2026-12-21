package auth

import (
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/heisenberg-os/backend/internal/config"
	"github.com/heisenberg-os/backend/internal/models"
	"github.com/heisenberg-os/backend/pkg/response"
)

type Handler struct {
	cfg *config.Config
}

func NewHandler(cfg *config.Config) *Handler { return &Handler{cfg: cfg} }

// Public registers the routes that need no login. limiter throttles register and login;
// logout is harmless, so a throttled client can always still sign out.
func (h *Handler) Public(rg *gin.RouterGroup, limiter gin.HandlerFunc) {
	g := rg.Group("/auth", limiter)
	g.POST("/register", h.register)
	g.POST("/login", h.login)
	rg.POST("/auth/logout", h.logout)
}

// Protected registers the routes that need a valid token. limiter throttles the password change,
// which would otherwise let a stolen session guess the password.
func (h *Handler) Protected(rg *gin.RouterGroup, limiter gin.HandlerFunc) {
	rg.GET("/auth/me", h.me)
	rg.POST("/auth/logout-all", h.logoutAll)
	rg.POST("/auth/password", limiter, h.changePassword)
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
		response.OK(c, http.StatusCreated, "Say my name", user)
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
		"user":       user,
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
	response.OK(c, http.StatusOK, "Who are you?", user)
}
