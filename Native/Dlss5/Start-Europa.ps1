# Local, non-commercial Editor use only. Keep DFC/RTX binaries out of Assets and player builds.
[CmdletBinding()]
param(
    [string] $BridgeRoot = 'F:\Project\Engine\urp-dlss5-bridge',
    [string] $UnityEditor = 'F:\Program Files\Unity7\Editor\Unity.exe',
    [string] $DlssNrSource,
    [switch] $SmokeTest
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path "$PSScriptRoot\..\..").Path
$tools = Join-Path $BridgeRoot 'DLSS5-Feeder\tools'
$root = Join-Path $project 'Library\EuropaDfc'
$runtime = Join-Path $root 'runtime'
$urpRuntime = Join-Path $tools 'editor-neural-runtime\runtime'
$useUrpLibrary = !$PSBoundParameters.ContainsKey('DlssNrSource')
if ($useUrpLibrary) {
    $DlssNrSource = Join-Path $BridgeRoot 'DLSS5-Feeder\nvngx_dlssnr.dll'
    # Pin the exact local URP reference, not a version string or a regenerated staging manifest.
    $urpSha256 = '8270B350CD82DE5CE89806872CDD6B6A9249B80836B91BBEB3573470744CC206'
    Write-Warning 'Local URP DLSSNR 310.8.0.0 has an invalid NVIDIA signature. SHA-256 verifies file identity only.'
}

function Assert-NeuralLibrary([string] $path) {
    $file = Get-Item -LiteralPath $path
    if ($useUrpLibrary) {
        if ((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ne $urpSha256) {
            throw "Unexpected URP DLSSNR binary: $path. Use -DlssNrSource for a signed NVIDIA build."
        }
        Write-Host "Matched local URP DLSSNR SHA-256: $path"
        return
    }
    $signature = Get-AuthenticodeSignature -LiteralPath $file.FullName
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch '^CN=NVIDIA Corporation,' -or
        $file.VersionInfo.ProductName -ne 'NVIDIA DLSSNR') {
        throw "Expected a signature-verified NVIDIA DLSSNR, got $($signature.Status) / $($file.VersionInfo.ProductName): $path"
    }
    Write-Host "Verified NVIDIA DLSSNR $($file.VersionInfo.ProductVersion): $path"
}

Assert-NeuralLibrary $DlssNrSource
$lockFile = Join-Path $project 'Temp\UnityLockfile'
if (Test-Path -LiteralPath $lockFile) {
    # An interrupted session can leave an unlocked file behind. Never remove Unity's lock.
    try { [IO.File]::Open($lockFile, 'Open', 'Read', 'None').Dispose() }
    catch [IO.IOException] { throw 'Save and close the ProjectEuropa Editor before starting a new neural session.' }
}
$version = ((Get-Content "$project\ProjectSettings\ProjectVersion.txt" -First 1) -split ': ')[1]
if (((Get-Item -LiteralPath $UnityEditor).VersionInfo.ProductVersion -split '_')[0] -ne $version) {
    throw "ProjectEuropa requires Unity $version. Supply the matching -UnityEditor path."
}

# Seed the stager's persistent profile once. Keep the vendor's dormant passes and any later user edits.
$profilePath = Join-Path $root 'user\deep-fried-chicken.cfg'
if (!(Test-Path -LiteralPath $profilePath)) {
    $balanced = @{
        layers = '1'
        neural_work_percent = '100'
        preserve_native_tone_color = '1'
        layer_1_nr_style = '1' # Natural
        layer_1_intensity = '1.200'
        layer_1_local_tone = '1.000'
        layer_1_local_structure = '1.300'
        layer_1_skin_structure = '1.000'
    }
    $template = Join-Path $BridgeRoot 'Deep-Fried-Chicken-v1.4.8-alpha\deep-fried-chicken.cfg'
    $settings = foreach ($line in Get-Content -LiteralPath $template) {
        $key = ($line -split '=', 2)[0]
        if ($balanced.ContainsKey($key)) { "$key=$($balanced[$key])" } else { $line }
    }
    New-Item -ItemType Directory -Path (Split-Path $profilePath) -Force | Out-Null
    Set-Content -LiteralPath $profilePath -Value $settings -Encoding ASCII
}

# Use the upstream host unchanged, with a separate configuration and log set for this project.
& "$tools\Stage-EditorNeuralRuntime.ps1" -RuntimeRoot $root -ReShadeBuildDirectory $urpRuntime -DlssNrSource $DlssNrSource
Assert-NeuralLibrary "$runtime\nvngx_dlssnr.dll"
$session = Join-Path $root ('logs\' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
New-Item -ItemType Directory -Path $session | Out-Null
foreach ($name in 'deep-fried-chicken.log','ReShade.log') {
    $log = Join-Path $runtime $name
    if (Test-Path -LiteralPath $log) { Move-Item -LiteralPath $log -Destination "$session\previous-$name" }
}
$unityArgs = @('-force-d3d12')
if ($SmokeTest) {
    $testLog = Join-Path $session 'Unity.log'
    # DFC needs a presenting Editor swapchain. Batch mode leaves the provider in CLAIMING.
    $unityArgs += @('-executeMethod','EuropaDlssSmoke.Run','-logFile',$testLog)
}
& "$tools\Start-UnityEditorWithDfc.ps1" -UnityEditorPath $UnityEditor -ProjectPath $project -RuntimeRoot $root -UnityArguments $unityArgs
Write-Host "DFC evidence: $runtime\deep-fried-chicken.log"
if (!$SmokeTest) {
    Write-Host 'Enter Play mode in Orbit or IceLand. F10 opens the ReShade panel. Normal Unity startup uses DLAA only.'
    return
}

# A frame can succeed even if Unity fails during graphics teardown. Require a clean exit too.
$receipt = Get-ChildItem "$root\logs\launcher-*.log" | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
$editorId = (Select-String -LiteralPath $receipt.FullName -Pattern '^pid=(\d+)$').Matches[0].Groups[1].Value
$editor = Get-Process -Id $editorId
$null = $editor.Handle
if (!$editor.WaitForExit(300000)) { throw "Editor test timed out: $testLog" }
$result = Select-String -LiteralPath $testLog -Pattern 'EUROPA_DLSS_(FAIL|PASS)|error CS\d+|Aborting batchmode' | Select-Object -First 1
if ($result) { Write-Host $result.Line }
if ($editor.ExitCode -ne 0 -or !$result -or $result.Line -notmatch 'EUROPA_DLSS_PASS Neural') {
    throw "Neural smoke test failed (Unity exit $($editor.ExitCode)): $testLog"
}
