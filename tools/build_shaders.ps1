# 重新编译 QML 里用到的着色器（改过 roundmask.frag 后跑一次）
# 用法： .\tools\build_shaders.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$qsb = Join-Path $root '.venv\Scripts\pyside6-qsb.exe'
if (-not (Test-Path $qsb)) { Write-Host "找不到 pyside6-qsb，请先 pip install PySide6" -ForegroundColor Red; exit 1 }

$src = Join-Path $root 'qml\Launcher\roundmask.frag'
$out = Join-Path $root 'qml\Launcher\roundmask.frag.qsb'
& $qsb --qt6 -o $out $src
if ($LASTEXITCODE -ne 0) { Write-Host "编译失败" -ForegroundColor Red; exit 1 }
Write-Host "已生成 $out" -ForegroundColor Green
