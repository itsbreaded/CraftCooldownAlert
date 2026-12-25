param([switch]$Test)
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    if ($Test) {
        go test ./...
        if ($LASTEXITCODE) { throw 'Tests failed' }
    }
    go build -trimpath -ldflags '-s -w -H=windowsgui' -o ..\dist\CraftCooldownAlert.exe .
    if ($LASTEXITCODE) { throw 'Build failed' }
} finally {
    Pop-Location
}
