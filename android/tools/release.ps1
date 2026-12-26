<#
Build the signed Android release. Run it yourself, in your own terminal:

    pwsh android/tools/release.ps1 -Key <private folder>\nfcraft-upload.jks

If the key file does not exist, keytool creates it first and asks for a new
password. The password is typed here, held by this process only while Gradle
runs, and never written to a file, a command line or a log. Keep the key file
outside this repository and back it up: updates to the app need it.
A script of your own may pass -Password as a SecureString instead of the prompt.
#>
param([Parameter(Mandatory)][string]$Key, [string]$Alias = 'nfcraft-upload', [securestring]$Password)
$ErrorActionPreference = 'Stop'
$android = Split-Path $PSScriptRoot -Parent
$repo = Split-Path $android -Parent
$Key = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Key)
if ($Key.StartsWith($repo + [IO.Path]::DirectorySeparatorChar, 'OrdinalIgnoreCase')) { throw 'Keep the key outside this repository.' }
$keytool = if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME 'bin/keytool' } else { 'keytool' }
if (-not (Test-Path -LiteralPath $Key)) {
    if (-not (Test-Path -LiteralPath (Split-Path $Key -Parent))) { throw 'The folder for the key does not exist.' }
    Write-Host 'Creating a new upload key. Choose a password you will not lose.'
    & $keytool -genkeypair -v -keystore $Key -storetype PKCS12 -alias $Alias -keyalg RSA -keysize 4096 -validity 10950 -dname 'CN=nfcraft'
    if ($LASTEXITCODE) { throw 'The key was not created.' }
}
$names = 'STORE_FILE', 'STORE_PASSWORD', 'KEY_ALIAS', 'KEY_PASSWORD' | ForEach-Object { "NFCRAFT_UPLOAD_$_" }
$typed = if ($Password) { $Password } else { Read-Host 'Upload key password' -AsSecureString }
try {
    $plain = [Net.NetworkCredential]::new('', $typed).Password
    $values = $Key, $plain, $Alias, $plain
    for ($i = 0; $i -lt 4; $i++) { Set-Item "env:$($names[$i])" $values[$i] }
    Push-Location $android
    try {
        # No daemon: nothing that has seen the password stays running.
        & ./gradlew.bat --no-daemon --console=plain -q :app:testDebugUnitTest :app:lintDebug :app:assembleDebug :app:assembleRelease :app:bundleRelease
        if ($LASTEXITCODE) { throw 'The build failed. Nothing to upload.' }
    } finally { Pop-Location }
} finally {
    $names | ForEach-Object { Remove-Item "env:$_" -ErrorAction SilentlyContinue }
    $plain = $values = $null
}
$out = Join-Path $android 'app/build/outputs'
$bundle = Join-Path $out 'bundle/release/app-release.aab'
$apk = Join-Path $out 'apk/release/app-release.apk'
if (-not (Test-Path -LiteralPath $apk)) { throw 'No signed APK was produced.' }
& $keytool -printcert -jarfile $bundle | Select-String 'SHA256:|Owner:'
Get-FileHash -Algorithm SHA256 $bundle, $apk | Format-List Path, Hash
Write-Host 'Signed. Upload the .aab to Play; the .apk is for your phone.'
