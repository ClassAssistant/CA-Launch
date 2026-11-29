# 用项目自带虚拟环境启动，不依赖当前 shell 激活的是哪个 python。
# 用法： .\run.ps1            正常启动
#        .\run.ps1 --page 2   透传参数
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$py = Join-Path $root '.venv\Scripts\python.exe'

if (-not (Test-Path $py)) {
    Write-Host "找不到虚拟环境：$py" -ForegroundColor Red
    Write-Host "先执行： python -m venv .venv; .\.venv\Scripts\python.exe -m pip install -r requirements.txt" -ForegroundColor Yellow
    exit 1
}

& $py (Join-Path $root 'main.py') @args
exit $LASTEXITCODE
