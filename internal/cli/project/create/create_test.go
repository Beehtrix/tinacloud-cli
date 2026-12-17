package create

import (
	"net/url"
	"strings"
	"testing"

	tinaconfig "tina.io/tinacloud-cli/internal/config"
	"tina.io/tinacloud-cli/internal/domain"
)

func TestCallbackStateIsLocalCallbackURL(t *testing.T) {
	got := callbackState(9999)
	if got != "http://localhost:9999" {
		t.Fatalf("callbackState(9999) = %q, want %q", got, "http://localhost:9999")
	}
}

func TestGithubAppInstallationURLEscapesState(t *testing.T) {
	githost := domain.GitHost{Server: "github.com", GitHubAppName: "tinacloud-app"}
	raw, err := githubAppInstallationURL(tinaconfig.Config{}, githost, callbackState(9999))
	if err != nil {
		t.Fatalf("githubAppInstallationURL returned error: %v", err)
	}
	if strings.ContainsAny(raw, " \t\n") {
		t.Fatalf("installation URL contains whitespace: %q", raw)
	}
	u, err := url.Parse(raw)
	if err != nil {
		t.Fatalf("installation URL is not parseable: %v", err)
	}
	if got := u.Query().Get("state"); got != "http://localhost:9999" {
		t.Fatalf("state query = %q, want %q", got, "http://localhost:9999")
	}
	if !strings.Contains(raw, "state=http%3A%2F%2Flocalhost%3A9999") {
		t.Fatalf("state is not query-escaped: %q", raw)
	}
}
