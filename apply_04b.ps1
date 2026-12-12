# Fixed signing key, so new builds install over the old app
$ErrorActionPreference = "Stop"
$root = (Get-Location).Path
$gradle = Join-Path $root "app\build.gradle.kts"
$flow = Join-Path $root ".github\workflows\build-apk.yml"
if (-not ((Test-Path $gradle) -and (Test-Path $flow))) { Write-Host "Wrong folder. Run this inside your PocketSuite project folder." -ForegroundColor Red; exit 1 }
$utf8 = New-Object System.Text.UTF8Encoding($false)

# 1. Make the key once, OUTSIDE the project so it never goes to GitHub as a file
$folder = Join-Path $HOME "PocketSuiteKey"
$key = Join-Path $folder "pocketsuite.keystore"
if (-not (Test-Path $key)) {
    $tool = "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe"
    if (-not (Test-Path $tool)) {
        $found = Get-Command keytool -ErrorAction SilentlyContinue
        if (-not $found) { Write-Host "Could not find keytool. Tell Claude." -ForegroundColor Red; exit 1 }
        $tool = $found.Source
    }
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    & $tool -genkeypair -keystore $key -storetype PKCS12 -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Pocket Suite"
    if (-not (Test-Path $key)) { Write-Host "The key was not made. Tell Claude." -ForegroundColor Red; exit 1 }
}

# 2. Tell the build to use it
$code = [System.IO.File]::ReadAllText($gradle)
if (-not $code.Contains("KEYSTORE_FILE")) {
    if (-not $code.Contains("android {")) { Write-Host "Could not update build.gradle.kts. Tell Claude." -ForegroundColor Red; exit 1 }
    $block = @'
android {
    signingConfigs {
        getByName("debug") {
            val keyPath = System.getenv("KEYSTORE_FILE")
            if (keyPath != null) {
                storeFile = file(keyPath)
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
            }
        }
    }
'@
    $at = $code.IndexOf("android {" , $code.IndexOf("`nandroid {"))
    $code = $code.Substring(0, $at) + $block + $code.Substring($at + "android {".Length)
    [System.IO.File]::WriteAllText($gradle, $code, $utf8)
}

$yml = [System.IO.File]::ReadAllText($flow)
if (-not $yml.Contains("KEYSTORE_BASE64")) {
    $mark = "      - name: Build debug APK"
    if (-not $yml.Contains($mark)) { Write-Host "Could not update build-apk.yml. Tell Claude." -ForegroundColor Red; exit 1 }
    $step = @'
      - name: Load signing key
        env:
          KEYSTORE_BASE64: ${{ secrets.KEYSTORE_BASE64 }}
        run: |
          if [ -z "$KEYSTORE_BASE64" ]; then echo "::error::The KEYSTORE_BASE64 secret is missing"; exit 1; fi
          echo "$KEYSTORE_BASE64" | base64 -d > "$RUNNER_TEMP/pocketsuite.keystore"
          echo "KEYSTORE_FILE=$RUNNER_TEMP/pocketsuite.keystore" >> "$GITHUB_ENV"


'@
    $yml = $yml.Replace($mark, $step.Replace("`r`n", "`n") + $mark)
    [System.IO.File]::WriteAllText($flow, $yml, $utf8)
}

# 3. Copy the key as text, ready to paste into a GitHub secret
[Convert]::ToBase64String([System.IO.File]::ReadAllBytes($key)) | Set-Clipboard
Write-Host "Done. Your key is saved in $folder and copied to the clipboard." -ForegroundColor Green
