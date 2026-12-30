$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$repository = 'mirkobrombin/foundation-lang'
$requested = if ($env:SETUP_FOUNDATION_VERSION) { $env:SETUP_FOUNDATION_VERSION } else { '1.x' }
$base = if ($env:SETUP_FOUNDATION_BASE) {
    $env:SETUP_FOUNDATION_BASE
} else {
    "https://github.com/$repository/releases/download"
}

function Fail([string] $message) {
    Write-Output "::error::$message"
    exit 1
}

switch ($env:RUNNER_ARCH) {
    'X64' {
        $platform = 'windows-x86_64'
        $studioArch = 'x64'
        $studioTools = 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64'
    }
    'ARM64' {
        $platform = 'windows-aarch64'
        $studioArch = 'arm64'
        $studioTools = 'Microsoft.VisualStudio.Component.VC.Tools.ARM64'
    }
    default { Fail "Foundation publishes no Windows SDK for $env:RUNNER_ARCH" }
}

if ($requested -match '^\d+\.\d+\.\d+$') {
    $version = $requested
} else {
    if ($requested -eq 'latest') {
        $prefix = ''
    } elseif ($requested -match '^(\d+\.)+x$') {
        $prefix = $requested.Substring(0, $requested.Length - 1)
    } else {
        Fail 'foundation-version must be an exact version, a release line such as 1.x, or latest'
    }
    $headers = @{ Accept = 'application/vnd.github+json' }
    if ($env:SETUP_FOUNDATION_TOKEN) {
        $headers.Authorization = "Bearer $env:SETUP_FOUNDATION_TOKEN"
    }
    $releases = Invoke-RestMethod -Headers $headers `
        -Uri "https://api.github.com/repos/$repository/releases?per_page=100"
    $version = $releases |
        Where-Object { -not $_.draft -and -not $_.prerelease } |
        ForEach-Object { $_.tag_name -replace '^v', '' } |
        Where-Object { $_ -match '^\d+\.\d+\.\d+$' -and $_.StartsWith($prefix) } |
        Sort-Object { [version] $_ } |
        Select-Object -Last 1
    if (-not $version) {
        Fail "no Foundation release matches $requested"
    }
}

$archive = "foundation-$version-$platform.zip"
$root = Join-Path $env:RUNNER_TOOL_CACHE "foundation\$version\$platform"
$compiler = Join-Path $root 'bin\foundationc.exe'
$cacheHit = Test-Path $compiler

if (-not $cacheHit) {
    $work = Join-Path $env:RUNNER_TEMP ("foundation-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $work | Out-Null
    $archivePath = Join-Path $work $archive
    Invoke-WebRequest -Uri "$base/v$version/$archive" -OutFile $archivePath
    Invoke-WebRequest -Uri "$base/v$version/$archive.sha256" -OutFile "$archivePath.sha256"
    $expected = ((Get-Content "$archivePath.sha256" -Raw).Trim() -split '\s+')[0].ToLowerInvariant()
    $actual = (Get-FileHash $archivePath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $expected) {
        Fail "$archive does not match its SHA-256 file"
    }
    Expand-Archive -Path $archivePath -DestinationPath $work
    New-Item -ItemType Directory -Force -Path (Split-Path $root) | Out-Null
    Move-Item (Join-Path $work "foundation-$version-$platform") $root
    Remove-Item -Recurse -Force $work
}

$installed = (& $compiler version | Out-String).Trim()
if ($installed -ne "foundationc $version") {
    Fail "installed SDK reports '$installed' instead of $version"
}

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$studio = if (Test-Path $vswhere) {
    & $vswhere -latest -products * -requires $studioTools -property installationPath
}
if ($studio) {
    $devCmd = Join-Path $studio 'Common7\Tools\VsDevCmd.bat'
    $before = @{}
    Get-ChildItem Env: | ForEach-Object { $before[$_.Name] = $_.Value }
    $known = $before['Path'] -split ';'
    $paths = [System.Collections.Generic.List[string]]::new()
    cmd /c "`"$devCmd`" -arch=$studioArch -host_arch=$studioArch -no_logo && set" | ForEach-Object {
        if ($_ -notmatch '^([^=]+)=(.*)$') {
            return
        }
        $name = $Matches[1]
        $value = $Matches[2]
        if ($name -eq 'Path') {
            foreach ($entry in $value -split ';') {
                if ($entry -and $known -notcontains $entry) {
                    $paths.Add($entry)
                }
            }
        } elseif ($before[$name] -ne $value) {
            Add-Content -Path $env:GITHUB_ENV -Value "$name=$value"
        }
    }
    $paths.Reverse()
    $paths | Add-Content -Path $env:GITHUB_PATH
} else {
    Write-Output '::warning::MSVC build tools were not found; foundationc can check code but cannot link native programs.'
}

Add-Content -Path $env:GITHUB_PATH -Value (Join-Path $root 'bin')
Add-Content -Path $env:GITHUB_ENV -Value "FOUNDATION_SDK_ROOT=$root"
Add-Content -Path $env:GITHUB_OUTPUT -Value "foundation-version=$version"
Add-Content -Path $env:GITHUB_OUTPUT -Value "foundation-root=$root"
Add-Content -Path $env:GITHUB_OUTPUT -Value "cache-hit=$($cacheHit.ToString().ToLowerInvariant())"
Write-Output "Installed $installed from $archive"
