# The cask for the brauliovc1/homebrew-tap repository, as Casks/bonsai.rb (README: brew install --cask
# brauliovc1/tap/bonsai). For each release, set version and sha256 from the dmg's line in the release's SHA256SUMS
# (RELEASING.md). Bonsai is notarized, so Homebrew installs it with no quarantine workaround.
cask "bonsai" do
  version "0.1.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

  url "https://github.com/brauliovc1/bonsai/releases/download/v#{version}/Bonsai-#{version}.dmg"
  name "Bonsai"
  desc "Menu-bar app that frees the disk space dev tools leave behind, safely"
  homepage "https://github.com/brauliovc1/bonsai"

  depends_on macos: ">= :sonoma"

  app "Bonsai.app"

  uninstall quit: "io.github.brauliovc1.bonsai"

  zap trash: [
    "~/Library/Application Support/Bonsai",
    "~/Library/Preferences/io.github.brauliovc1.bonsai.plist",
  ]
end
