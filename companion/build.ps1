param([switch]$Test)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$out = [IO.Path]::GetFullPath((Join-Path $root '..\dist'))
New-Item -ItemType Directory -Path $out -Force | Out-Null
$work = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ("cca-build-" + [guid]::NewGuid()))
$cache = Join-Path $env:LOCALAPPDATA 'CraftCooldownAlert-build\sources'
New-Item -ItemType Directory -Path $cache -Force | Out-Null

function Get-VerifiedSource($base, $file, $hash) {
    $dest = Join-Path $cache (Split-Path $file -Leaf)
    if ((Test-Path -LiteralPath $dest) -and (Get-FileHash $dest).Hash -eq $hash) { return }
    $download = Join-Path $work.FullName 'source.tmp'
    Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/$base/$file" -OutFile $download
    if ((Get-FileHash $download).Hash -ne $hash) { throw "Source hash mismatch for $file" }
    Move-Item -LiteralPath $download -Destination $dest -Force
}

function Invoke-Compiler {
    & cl.exe @args
    if ($LASTEXITCODE) { throw 'Compilation failed' }
}

Push-Location $work.FullName
try {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vs) { throw 'Install MSVC x64 and the Windows SDK (Desktop development with C++).' }
    Import-Module "$vs\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"
    Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64 -no_logo' | Out-Null

    # Monocypher 4.0.3 and yyjson 0.13.0. No package manager or DLLs needed.
    $crypto = 'LoupVaillant/Monocypher/ab2b16dd619ad5f6979a4fbe69cfa324a6fcc35f'
    Get-VerifiedSource $crypto src/monocypher.c F1F838CDD483BDEBE0DF0FF5C5ED60535E496F769C6A2F933AC4C0B114207123
    Get-VerifiedSource $crypto src/monocypher.h FCAF6ED771358BB4F40FBA016F6518AE86EC02B1B877D2CC35AD92D3A26FD7B3
    Get-VerifiedSource $crypto src/optional/monocypher-ed25519.c CE0D2F8E32CA8F66398BA5B3456CC74327C3EFF14E7B950CE7D57BE9025CC453
    Get-VerifiedSource $crypto src/optional/monocypher-ed25519.h 3A3035181F991A158D0E1C7567258F0BAE8BA0F1F23C5512B4A1DB1B3C9730CE
    $json = 'ibireme/yyjson/6447536015f3d600f3d65323b10976103b337ca7'
    Get-VerifiedSource $json src/yyjson.c D2D58EF0A3B2267862DC363832C4F3185FD375AEA933D5D3419D1A940D6ECE2E
    Get-VerifiedSource $json src/yyjson.h EF803CDA5C06B8962FACE6DFA39C3284B3BCF3E73F4D7317664690CC779679CA
    $flags = @('/nologo','/O1','/MT','/MP','/Gy','/Gw','/utf-8',"/I$cache",'/DUNICODE','/D_UNICODE','/DNOMINMAX','/DWIN32_LEAN_AND_MEAN')
    Invoke-Compiler @flags /c /DYYJSON_DISABLE_WRITER=1 "$cache\yyjson.c" "$cache\monocypher.c" "$cache\monocypher-ed25519.c"
    $cpp = @('/std:c++20','/EHsc','/W4','/permissive-','/DYYJSON_DISABLE_WRITER=1')
    Invoke-Compiler @flags @cpp /c "$root\model.cpp" "$root\update.cpp"
    $objects = @('model.obj','update.obj','yyjson.obj','monocypher.obj','monocypher-ed25519.obj')
    $libs = @('user32.lib','advapi32.lib','bcrypt.lib','shell32.lib','gdi32.lib','winhttp.lib','delayimp.lib')
    & rc.exe /nologo "/I$root" /fo app.res "$root\app.rc"
    if ($LASTEXITCODE) { throw 'Resource compilation failed' }
    Invoke-Compiler @flags @cpp "$root\app.cpp" @objects app.res @libs "/Fe$out\CraftCooldownAlert.exe" /link /SUBSYSTEM:WINDOWS '/OPT:REF,ICF' /DELAYLOAD:winhttp.dll
    if ($Test) {
        Invoke-Compiler @flags @cpp "$root\tests.cpp" @objects @libs /Fetests.exe /link '/OPT:REF,ICF'
        & .\tests.exe
        if ($LASTEXITCODE) { throw 'Tests failed' }
    }
} finally {
    Pop-Location
    # Only compiler outputs in this build's fresh, flat temporary directory.
    Get-ChildItem -LiteralPath $work.FullName -File | Remove-Item
    Remove-Item -LiteralPath $work.FullName
}
