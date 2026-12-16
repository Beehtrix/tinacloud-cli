package logout

import (
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v4"
	"tina.io/tinacloud-cli/internal/config"
)

// tokenCachePath redirects the user config dir to a temp dir and returns the
// path where ClearTokens expects the token cache to live.
func tokenCachePath(t *testing.T) string {
	t.Helper()

	dir := t.TempDir()
	t.Setenv("HOME", dir)            // darwin: $HOME/Library/Application Support
	t.Setenv("XDG_CONFIG_HOME", dir) // linux: $XDG_CONFIG_HOME
	t.Setenv("AppData", dir)         // windows: %AppData%

	configDir, err := os.UserConfigDir()
	if err != nil {
		t.Fatalf("os.UserConfigDir() = %v", err)
	}
	return filepath.Join(configDir, "tinacloud", "cache", "tokens.json")
}

func accessToken(t *testing.T, claims jwt.MapClaims) string {
	t.Helper()

	token, err := jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString([]byte("test-secret"))
	if err != nil {
		t.Fatalf("SignedString() = %v", err)
	}
	return token
}

// captureStdout returns everything fn writes to os.Stdout.
func captureStdout(t *testing.T, fn func()) string {
	t.Helper()

	r, w, err := os.Pipe()
	if err != nil {
		t.Fatalf("os.Pipe() = %v", err)
	}
	original := os.Stdout
	os.Stdout = w
	defer func() { os.Stdout = original }()

	fn()

	w.Close()
	out, err := io.ReadAll(r)
	if err != nil {
		t.Fatalf("ReadAll() = %v", err)
	}
	return string(out)
}

func TestLogout(t *testing.T) {
	expired := time.Now().Add(-time.Hour).Unix()
	tokenCache := func(accessToken string) string {
		return fmt.Sprintf(`{"access_token":%q,"refresh_token":"refresh-1"}`, accessToken)
	}

	tests := []struct {
		name         string
		cache        string
		revokeStatus int
		wantSession  string
		wantErr      bool
	}{
		{
			name:         "ends session from expired access token",
			cache:        tokenCache(accessToken(t, jwt.MapClaims{"sid": "session_1", "exp": expired})),
			revokeStatus: http.StatusOK,
			wantSession:  "session_1",
		},
		{
			name:         "reports failed request",
			cache:        tokenCache(accessToken(t, jwt.MapClaims{"sid": "session_1"})),
			revokeStatus: http.StatusInternalServerError,
			wantSession:  "session_1",
			wantErr:      true,
		},
		{
			name:  "clears sign-in without a session",
			cache: tokenCache(accessToken(t, jwt.MapClaims{"sub": "user-1", "exp": expired})),
		},
		{
			name:    "reports unreadable access token",
			cache:   tokenCache("not-a-jwt"),
			wantErr: true,
		},
		{
			name:    "reports unreadable token cache",
			cache:   "{",
			wantErr: true,
		},
		{
			name: "succeeds when not signed in",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			tokenPath := tokenCachePath(t)
			if tc.cache != "" {
				if err := os.MkdirAll(filepath.Dir(tokenPath), 0700); err != nil {
					t.Fatalf("MkdirAll: %v", err)
				}
				if err := os.WriteFile(tokenPath, []byte(tc.cache), 0600); err != nil {
					t.Fatalf("WriteFile: %v", err)
				}
			}

			var gotSessions []string
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				gotSessions = append(gotSessions, r.PostFormValue("session_id"))
				w.WriteHeader(tc.revokeStatus)
			}))
			defer server.Close()

			cfg := config.Config{TinaCloud: config.TinaCloudConfig{IdentityEndpoint: server.URL}}

			var err error
			stdout := captureStdout(t, func() { err = runLogout(cfg) })

			if gotErr := err != nil; gotErr != tc.wantErr {
				t.Errorf("runLogout() = %v, want error presence = %t", err, tc.wantErr)
			}
			if gotSuccess := strings.Contains(stdout, "Successfully signed out"); gotSuccess == tc.wantErr {
				t.Errorf("runLogout() printed %q, want success message = %t", stdout, !tc.wantErr)
			}

			if _, err := os.Stat(tokenPath); !os.IsNotExist(err) {
				t.Errorf("token file present after runLogout(), stat err = %v", err)
			}

			var wantSessions []string
			if tc.wantSession != "" {
				wantSessions = []string{tc.wantSession}
			}
			if !slices.Equal(gotSessions, wantSessions) {
				t.Errorf("revoked sessions = %q, want %q", gotSessions, wantSessions)
			}
		})
	}
}
