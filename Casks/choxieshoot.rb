cask "choxieshoot" do
  version :latest
  sha256 :no_check

  url "https://github.com/Choxie77/Choxieshoot/releases/latest/download/Choxieshoot.dmg"
  name "Choxieshoot"
  desc "Lightweight screenshot, screen recording, face cam, OCR, and local studio app"
  homepage "https://github.com/Choxie77/Choxieshoot"

  depends_on macos: ">= :big_sur"

  app "Choxieshoot.app"

  postflight do
    system_command "/usr/bin/xattr",
                   args:         ["-dr", "com.apple.quarantine", "#{appdir}/Choxieshoot.app"],
                   must_succeed: false
  end

  zap trash: [
    "~/Library/Preferences/com.choxieshoot.app.plist",
  ]
end
