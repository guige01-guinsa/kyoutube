$ErrorActionPreference = 'Stop'
$verify = Join-Path $PSScriptRoot '../verify-preview-firebase.ps1'
function New-Fixture {
    return @{
        project_info = @{project_id='sample'; project_number='123'}
        client = @(@{
            client_info = @{
                android_client_info = @{package_name='com.kyoutube.app'}
                mobilesdk_app_id = '1:123:android:abc'
            }
            api_key = @(@{ current_key = 'test-only' })
            oauth_client = @()
        })
    }
}
function Assert-Rejected($fixture, $message) {
    try { & $verify -Config $fixture }
    catch {
        if ($_.Exception.Message -notlike "*$message*") { throw }
        return
    }
    throw "Expected rejection: $message"
}
& $verify -Config (New-Fixture)
$f = New-Fixture
$f.client[0].client_info.android_client_info.package_name='example.other'
Assert-Rejected $f 'one matching'
$f = New-Fixture
$f.client += $f.client[0]
Assert-Rejected $f 'one matching'
$f = New-Fixture
$f.project_info.project_number='999'
Assert-Rejected $f 'do not match'
$f = New-Fixture
$f.project_info.project_id=''
Assert-Rejected $f 'project field'
$f = New-Fixture
$f.client[0].api_key=@()
Assert-Rejected $f 'API configuration'
Write-Host '6 preview Firebase validation cases passed.'
