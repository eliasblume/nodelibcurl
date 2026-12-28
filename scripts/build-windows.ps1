#Requires -Version 7.4
# Run after npm ci --ignore-scripts, with native Node 26 on PATH.
param(
    [Parameter(Mandatory)]
    [ValidateSet('arm64', 'x64')]
    [string] $Arch
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$Arch = $Arch.ToLowerInvariant()
$repo = Split-Path -Parent $PSScriptRoot
$moduleRoot = Join-Path $repo 'node_modules/node-libcurl'
$gyp = Join-Path $repo 'node_modules/node-gyp/bin/node-gyp.js'
$node = (Get-Command node.exe).Source
$runtime = & $node -p 'process.platform + "-" + process.arch + "-" + process.versions.node'
if ($runtime -notlike "win32-$Arch-26.*" -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() -ne $Arch) {
    throw "Expected native Windows $Arch with Node 26, found $runtime on $([Runtime.InteropServices.RuntimeInformation]::OSArchitecture)."
}
if (!(Test-Path -LiteralPath $gyp) -or !(Test-Path -LiteralPath "$moduleRoot/binding.gyp")) {
    throw 'Install the locked dependencies with npm ci --ignore-scripts first.'
}
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$librarian = & $vswhere -latest -products '*' -find "VC\Tools\MSVC\*\bin\Host$Arch\$Arch\lib.exe" |
    Sort-Object -Descending | Select-Object -First 1
if (!$librarian) { throw "Missing native $Arch MSVC tools." }
$dumpbin = Join-Path (Split-Path -Parent $librarian) 'dumpbin.exe'

# Pin the complete ports tree, including SHA512s for curl 8.24.0, OpenSSL
# 3.5.10, nghttp2 1.72.0, Brotli 1.2.1, zlib 1.4 and their build tools.
$ports = '66627352a6f9913c1e29d5776c1df82d8730e824'
$toolRelease = '2026-11-30'
$toolDigest = @{
    arm64 = '24812d9349972037c5cb5c21d535a7a86904845463eb16041bfbe6165dbc3ecf'
    x64   = '7c4019759e715731e068fe689b91e3c95c0dd2d3e64da80300c0e90cc3ca565b'
}
$asset = if ($Arch -eq 'arm64') { 'vcpkg-arm64.exe' } else { 'vcpkg.exe' }
$triplet = "$Arch-windows-static-md"
$cache = Join-Path $repo '.cache/vcpkg-binaries'
# Keep the checkout and all build paths short. Cache only vcpkg's ABI-keyed archives.
$tempRoot = $env:RUNNER_TEMP ?? [IO.Path]::GetTempPath()
$work = Join-Path $tempRoot ("nlc-" + [IO.Path]::GetRandomFileName())
$vcpkg = Join-Path $work 'v'
$installed = Join-Path $work 'i'
$triplets = Join-Path $work 'triplets'

function Invoke-WithRetry([scriptblock] $Operation) {
    try {
        & $Operation
    } catch {
        Write-Warning "Retrying in 5 seconds. $($_.Exception.Message)"
        Start-Sleep -Seconds 5
        & $Operation
    }
}

$originalLocalAppData = $env:LOCALAPPDATA
$originalInstalledRoot = $env:NODE_LIBCURL_VCPKG_INSTALLED_ROOT
New-Item -ItemType Directory -Path $work | Out-Null
try {
    New-Item -ItemType Directory -Force -Path $cache, $triplets | Out-Null
    git init --quiet $vcpkg
    Invoke-WithRetry {
        git -C $vcpkg fetch --quiet --depth=1 --no-tags https://github.com/microsoft/vcpkg.git $ports
    }
    git -C $vcpkg -c core.autocrlf=false -c core.longpaths=true checkout --quiet --detach $ports
    if ((git -C $vcpkg rev-parse HEAD) -ne $ports) { throw 'Unexpected vcpkg registry commit.' }

    $exe = Join-Path $vcpkg 'vcpkg.exe'
    Invoke-WebRequest "https://github.com/microsoft/vcpkg-tool/releases/download/$toolRelease/$asset" `
        -OutFile $exe -MaximumRetryCount 2 -RetryIntervalSec 5
    if ((Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash -ne $toolDigest[$Arch]) {
        throw "SHA256 mismatch for $asset from vcpkg-tool $toolRelease."
    }

    # node-libcurl's binding.gyp expects this triplet name and the /MD CRT.
    # HTTP2 enables Schannel too. Prefer OpenSSL with the Windows trust store.
    @"
set(VCPKG_TARGET_ARCHITECTURE $Arch)
set(VCPKG_CRT_LINKAGE dynamic)
set(VCPKG_LIBRARY_LINKAGE static)
set(VCPKG_BUILD_TYPE release)
if(PORT STREQUAL "curl")
    set(VCPKG_CMAKE_CONFIGURE_OPTIONS -DCURL_DEFAULT_SSL_BACKEND=openssl -DCURL_CA_NATIVE=ON)
endif()
"@ | Set-Content -LiteralPath "$triplets/$triplet.cmake"

    $installArgs = @(
        'install', "curl[core,brotli,http2,openssl,sspi,websockets,winidn]:$triplet"
        '--classic', '--disable-metrics', "--vcpkg-root=$vcpkg", "--host-triplet=$Arch-windows"
        "--overlay-triplets=$triplets", "--x-install-root=$installed", "--downloads-root=$vcpkg/downloads"
        "--binarysource=clear;files,$cache,readwrite"
        '--clean-buildtrees-after-build', '--clean-packages-after-build'
    )
    Invoke-WithRetry { & $exe @installArgs }

    # Upstream's openssl-disable.js renames the OpenSSL headers in node-gyp's
    # cache. Give both tools an isolated cache for this invocation.
    $env:LOCALAPPDATA = $work
    $env:NODE_LIBCURL_VCPKG_INSTALLED_ROOT = $installed
    $bindingDir = "$moduleRoot/lib/binding".Replace('\', '/')
    # Set these on node-gyp so config.gypi overrides Node 26's clang ThinLTO
    # flags before MSBuild generates the cl.exe and link.exe command lines.
    Invoke-WithRetry {
        & $node $gyp clean configure "--directory=$moduleRoot" --release "--arch=$Arch" `
            --enable-thin-lto=false --enable-lto=false -- `
            '-Dmodule_name=node_libcurl' "-Dmodule_path=$bindingDir"
    }

    # node.lib also exports Node's OpenSSL. Linking it first otherwise mixes
    # two OpenSSL builds in one addon. Restrict the isolated, checksum-verified
    # SDK's import library to the Node-API and libuv symbols the binding uses.
    $version = & $node -p 'process.versions.node'
    $nodeLib = "$work/node-gyp/Cache/$version/$Arch/node.lib"
    $exports = & $dumpbin /NOLOGO /LINKERMEMBER:1 $nodeLib | ForEach-Object {
        if ($_ -cmatch '^\s*[0-9A-Fa-f]+\s+((?:napi_|node_api_|uv_)\w+)\s*$') { $Matches[1] }
    }
    if (!$exports) { throw 'No Node-API or libuv symbols found in node.lib.' }
    @('LIBRARY node.exe', 'EXPORTS') + $exports | Set-Content -LiteralPath "$work/node.def" -Encoding ascii
    & $librarian /NOLOGO "/DEF:$work/node.def" "/OUT:$nodeLib" "/MACHINE:$Arch"
    & $node $gyp build "--directory=$moduleRoot" --release "--arch=$Arch"
    $dependencies = & $dumpbin /NOLOGO /DEPENDENTS "$bindingDir/node_libcurl.node"
    $shared = $dependencies -match '^\s*(?:lib)?(?:curl|ssl|crypto|brotli|nghttp2|zlib|zs)[\w.-]*\.dll\s*$'
    if ($shared) { throw "Expected static libraries, found $shared" }
    & $node "$PSScriptRoot/windows/verify.cjs" $Arch

    $notices = Join-Path $repo 'artifacts/notices'
    New-Item -ItemType Directory -Force -Path $notices | Out-Null
    foreach ($port in 'curl', 'openssl', 'nghttp2', 'brotli', 'zlib') {
        Copy-Item -LiteralPath "$installed/$triplet/share/$port/copyright" -Destination "$notices/$port.txt"
    }
    Copy-Item -LiteralPath "$repo/node_modules/node-addon-api/LICENSE.md" -Destination "$notices/node-addon-api.txt"
    # node-gyp compiles its Windows delay-load hook into the addon.
    Copy-Item -LiteralPath "$repo/node_modules/node-gyp/LICENSE" -Destination "$notices/node-gyp.txt"
} finally {
    $env:LOCALAPPDATA = $originalLocalAppData
    $env:NODE_LIBCURL_VCPKG_INSTALLED_ROOT = $originalInstalledRoot
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction Continue
}
