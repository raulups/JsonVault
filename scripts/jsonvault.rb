cask "jsonvault" do
  version "1.0.0"
  sha256 "REPLACE_WITH_SHA256_FROM_BUILD_OUTPUT"

  url "https://github.com/raulups/JsonVault/releases/download/v#{version}/JSONVault-#{version}.dmg",
      verified: "github.com/raulups/JsonVault"
  name "JSON Vault"
  desc "Native macOS menu bar app for cleaning, storing and comparing JSON payloads"
  homepage "https://github.com/raulups/JsonVault"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :sonoma"
  depends_on arch: [:arm64, :x86_64]

  app "JSONVault.app"

  zap trash: [
    "~/Library/Application Support/JSON Vault",
    "~/Library/Preferences/com.raul.jsonvault.plist",
    "~/Library/Caches/com.raul.jsonvault",
    "~/Library/Saved Application State/com.raul.jsonvault.savedState",
  ]
end
