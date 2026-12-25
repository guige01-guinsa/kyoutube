param([Parameter(Mandatory=$true)][string]$BundlePath)
$ErrorActionPreference = 'Stop'
$path = (Resolve-Path -LiteralPath $BundlePath).Path
# Keep each JVM setting in one argument in PowerShell. Do not dump signer details.
$result = & jarsigner '-J-Duser.language=en' '-J-Duser.country=US' '-verify' $path 2>&1
$exit = $LASTEXITCODE
$message = $result -join "`n"
if ($exit -ne 0) { throw "jarsigner failed (exit $exit)." }
if ($message -match 'unsigned entries|jar is unsigned|treated as unsigned') {
    throw 'Unsigned content detected.'
}
if ($message -notmatch '(?m)^\s*jar verified\.\s*$') { throw 'Missing JDK signature verification result.' }
Write-Host 'JDK signature verification succeeded.'
