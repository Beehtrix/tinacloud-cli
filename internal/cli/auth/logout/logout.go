package logout

import (
	"errors"
	"fmt"

	"tina.io/tinacloud-cli/internal/auth"
	"tina.io/tinacloud-cli/internal/command"
	"tina.io/tinacloud-cli/internal/config"
)

func Command(cfg config.Config) *command.Command {
	return &command.Command{
		Name:        "logout",
		Description: "Log out of a TinaCloud account",
		Run: func(args []string) error {
			return runLogout(cfg)
		},
	}
}

func runLogout(cfg config.Config) error {
	// A failure to end the session must never block clearing the saved sign-in.
	sessionErr := endSession(cfg)

	if err := auth.ClearTokens(); err != nil {
		return errors.Join(fmt.Errorf("failed to clear auth tokens: %w", err), sessionErr)
	}

	if sessionErr != nil {
		return fmt.Errorf("signed out on this device, but could not end your TinaCloud session: %w", sessionErr)
	}

	fmt.Println("✅️ Successfully signed out of your TinaCloud account")
	return nil
}

func endSession(cfg config.Config) error {
	tokens, err := auth.PeekTokens()
	if errors.Is(err, auth.ErrUnauthenticated) {
		return nil
	}
	if err != nil {
		return err
	}

	claims, err := auth.DecodeAccessToken(tokens.AccessToken)
	if err != nil {
		return err
	}

	// Sign-ins saved by older versions have no session to end.
	if claims.SessionID == "" {
		return nil
	}

	return auth.RevokeSession(cfg, claims.SessionID)
}
