package auth

import (
	"fmt"
	"io"
	"net/url"

	"tina.io/tinacloud-cli/internal/config"
	"tina.io/tinacloud-cli/internal/httpclient"
)

// RevokeSession ends the sign-in session upstream.
func RevokeSession(cfg config.Config, sessionID string) error {
	params := url.Values{}
	params.Set("session_id", sessionID)

	// Errors skip httpclient.ClassifyHTTPError: its "please try again" is wrong
	// here, as the saved sign-in is cleared before the user could retry.
	resp, err := httpclient.Client.PostForm(fmt.Sprintf("%s/oauth/revoke", cfg.TinaCloud.IdentityEndpoint), params)
	if err != nil {
		return fmt.Errorf("failed to post session for revocation: %w", err)
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return fmt.Errorf("failed to read session revocation response: %w", err)
	}

	if resp.StatusCode > 299 {
		return fmt.Errorf("failed to revoke session. received response status of '%d': %s", resp.StatusCode, string(body))
	}

	return nil
}
