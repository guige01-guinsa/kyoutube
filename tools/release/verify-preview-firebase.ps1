# Preview uses Firebase Core + Messaging. Sign-in uses Supabase browser OAuth.
param([Parameter(Mandatory = $true)][object]$Config)
$ErrorActionPreference = 'Stop'

$apps = @($Config.client | Where-Object {
    $_.client_info.android_client_info.package_name -ceq 'com.kyoutube.app'
})
if ($apps.Count -ne 1) { throw 'Expected one matching Firebase Android app.' }
$app = $apps[0]
foreach ($field in @('project_number', 'project_id')) {
    if ([string]::IsNullOrWhiteSpace($Config.project_info.$field)) {
        throw "Missing Firebase project field: $field"
    }
}
$number = [string]$Config.project_info.project_number
if ($number -notmatch '^\d+$' -or
    $app.client_info.mobilesdk_app_id -cnotmatch "^1:$($number):android:[a-fA-F0-9]+$") {
    throw 'Firebase Android app and project do not match.'
}
if (@($app.api_key | Where-Object {
    -not [string]::IsNullOrWhiteSpace($_.current_key)
}).Count -eq 0) { throw 'Firebase Android API configuration is incomplete.' }

$pubspec = Get-Content -LiteralPath 'pubspec.yaml' -Raw
if ($pubspec -match '(?m)^\s*(google_sign_in|firebase_auth)\s*:' -or
    $pubspec -notmatch '(?m)^\s*supabase_flutter\s*:') {
    throw 'Sign-in dependencies changed. Review native OAuth requirements.'
}
$login = Get-Content -LiteralPath 'lib/features/auth/presentation/login_page.dart' -Raw
$redirect = Get-Content -LiteralPath 'lib/core/auth/oauth_redirect.dart' -Raw
$manifest = Get-Content -LiteralPath 'android/app/src/main/AndroidManifest.xml' -Raw
if ($login -notmatch 'auth\.signInWithOAuth\(\s*OAuthProvider\.google,\s*redirectTo:\s*oauthRedirectUri,' -or
    $login -notmatch 'LaunchMode\.inAppBrowserView' -or
    $redirect -cnotmatch "'io\.supabase\.kyoutube://login-callback/'" -or
    $manifest -notmatch 'android:scheme="io\.supabase\.kyoutube"' -or
    $manifest -notmatch 'android:host="login-callback"') {
    throw 'Supabase browser sign-in or Android callback does not match the reviewed preview.'
}
