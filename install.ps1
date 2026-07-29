# AntiGravity-K-Flow 스킬 설치
# ~/.claude/skills/<skill> 을 이 저장소로 잇는 디렉터리 정션을 만든다(관리자 권한 불필요).
[CmdletBinding()]
param(
    [switch]$Uninstall,
    [switch]$Copy   # 정션 대신 복사로 설치
)

$ErrorActionPreference = 'Stop'

$repoRoot  = Split-Path -Parent $MyInvocation.MyCommand.Path
$srcRoot   = Join-Path $repoRoot 'skills'
$destRoot  = Join-Path $HOME '.claude\skills'

if (-not (Test-Path $srcRoot)) { throw "스킬 디렉터리 없음: $srcRoot" }
if (-not (Test-Path $destRoot)) { New-Item -ItemType Directory -Path $destRoot | Out-Null }

foreach ($skill in Get-ChildItem -Path $srcRoot -Directory) {
    $dest = Join-Path $destRoot $skill.Name

    if (Test-Path $dest) {
        $item = Get-Item $dest -Force
        $isLink = $item.LinkType -in @('Junction', 'SymbolicLink')
        if (-not ($isLink -or $Uninstall)) {
            Write-Host "SKIP  $($skill.Name) — 실제 디렉터리가 이미 있음: $dest" -ForegroundColor Yellow
            Write-Host "      직접 확인 후 옮기거나 지우고 다시 실행할 것."
            continue
        }
        if ($isLink) { $item.Delete() } else { Remove-Item $dest -Recurse -Force }
        Write-Host "제거  $dest"
    }

    if ($Uninstall) { continue }

    if ($Copy) {
        Copy-Item -Path $skill.FullName -Destination $dest -Recurse
        Write-Host "복사  $($skill.Name) -> $dest" -ForegroundColor Green
    } else {
        New-Item -ItemType Junction -Path $dest -Target $skill.FullName | Out-Null
        Write-Host "연결  $($skill.Name) -> $dest" -ForegroundColor Green
    }
}

if ($Uninstall) {
    Write-Host "`n제거 완료." -ForegroundColor Green
    return
}

Write-Host ""
if (Get-Command agy -ErrorAction SilentlyContinue) {
    Write-Host "agy CLI: $((Get-Command agy).Source)" -ForegroundColor Green
} else {
    Write-Host "경고: agy CLI를 PATH에서 찾을 수 없다. Antigravity CLI 설치 후 다시 확인할 것." -ForegroundColor Yellow
}
Write-Host "설치 완료. Claude Code를 다시 시작하면 /k-write 를 쓸 수 있다." -ForegroundColor Green
