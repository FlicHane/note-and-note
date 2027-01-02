[CmdletBinding()]
param(
    [ValidateSet('all', 'windows', 'android')]
    [string]$Platform = 'all',
    [string]$Flutter = '',
    [string]$Repository = '',
    [string]$TargetBranch = 'main',
    [string]$Title = '',
    [Parameter(Mandatory = $true)]
    [string]$Notes
)

$ErrorActionPreference = 'Stop'
$utf8Encoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = $utf8Encoding
[Console]::OutputEncoding = $utf8Encoding
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location -LiteralPath $projectRoot

function Convert-ToReleaseVersion([string]$Tag) {
    if ($Tag -match '^v?([0-9]+\.[0-9]+\.[0-9]+)$') {
        return [Version]$Matches[1]
    }
    return $null
}

function Get-LatestOfficialRelease([string]$Repo) {
    $raw = & gh api "repos/$Repo/releases/latest" 2>$null
    if ($LASTEXITCODE -ne 0 -or $null -eq $raw) {
        return $null
    }
    return (($raw -join "`n") | ConvertFrom-Json)
}

if ($null -eq (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw '找不到 GitHub CLI：gh'
}

if ([string]::IsNullOrWhiteSpace($Repository)) {
    $repositoryJson = & gh repo view --json nameWithOwner
    if ($LASTEXITCODE -ne 0) {
        throw '无法确定当前 GitHub 仓库'
    }
    $Repository = ($repositoryJson | ConvertFrom-Json).nameWithOwner
}
if ($Repository -notmatch '^[^/]+/[^/]+$') {
    throw "GitHub 仓库格式无效：$Repository"
}

$status = @(& git status --porcelain)
if ($LASTEXITCODE -ne 0) {
    throw '读取 Git 工作区状态失败'
}
if ($status.Count -gt 0) {
    throw '工作区不干净，请先提交并推送全部改动'
}

$currentBranch = (& git branch --show-current).Trim()
if ($currentBranch -ne $TargetBranch) {
    throw "正式发布必须从 $TargetBranch 执行，当前分支是 $currentBranch"
}

$remoteRefs = @(& git ls-remote origin "refs/heads/$TargetBranch")
if ($LASTEXITCODE -ne 0 -or $remoteRefs.Count -eq 0) {
    throw "无法读取远端分支：$TargetBranch"
}
$remoteCommit = ($remoteRefs[0] -split '\s+')[0]
$localCommit = (& git rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0 -or $remoteCommit -ne $localCommit) {
    throw "本地 $TargetBranch 尚未推送到远端"
}

$versionLine = Select-String -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') `
    -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)$'
if ($null -eq $versionLine) {
    throw 'pubspec.yaml 中缺少有效的 version: x.y.z+n'
}
$releaseVersion = $versionLine.Matches[0].Groups[1].Value
$buildNumber = $versionLine.Matches[0].Groups[2].Value

$appVersionSource = Get-Content -Raw -LiteralPath (
    Join-Path $projectRoot 'lib\app_version.dart'
)
$appVersionMatch = [regex]::Match(
    $appVersionSource,
    "defaultValue:\s*'([0-9]+\.[0-9]+\.[0-9]+)'"
)
if (-not $appVersionMatch.Success) {
    throw 'lib/app_version.dart 中缺少有效的默认版本号'
}
if ($appVersionMatch.Groups[1].Value -ne $releaseVersion) {
    throw "版本号不一致：pubspec.yaml=$releaseVersion，" +
        "lib/app_version.dart=$($appVersionMatch.Groups[1].Value)"
}

$tag = "v$releaseVersion"
$existingTags = @(& git ls-remote --tags origin "refs/tags/$tag")
if ($LASTEXITCODE -ne 0) {
    throw "读取远端标签失败：$tag"
}
if ($existingTags.Count -gt 0) {
    throw "远端已存在标签：$tag"
}

$latest = Get-LatestOfficialRelease $Repository
if ($null -eq $latest) {
    $releasesRaw = & gh api "repos/$Repository/releases?per_page=100"
    if ($LASTEXITCODE -ne 0) {
        throw "无法读取仓库发布信息：$Repository"
    }
    $publishedReleases = @(
        (($releasesRaw -join "`n") | ConvertFrom-Json) |
            Where-Object {
                -not [bool]$_.draft -and -not [bool]$_.prerelease
            }
    )
    if ($publishedReleases.Count -gt 0) {
        throw '无法通过 /releases/latest 读取当前正式版'
    }
} else {
    $previousTag = [string]$latest.tag_name
    $previousVersion = Convert-ToReleaseVersion $previousTag
    if ($null -eq $previousVersion) {
        throw "无法解析当前最新正式版版本号：$previousTag"
    }
    if ([Version]$releaseVersion -le $previousVersion) {
        throw "新版本 $releaseVersion 必须高于当前最新正式版 " +
            "$previousVersion（$previousTag）"
    }
}

$packageArguments = @{
    Platform = $Platform
    SkipDelivery = $true
}
if (-not [string]::IsNullOrWhiteSpace($Flutter)) {
    $packageArguments.Flutter = $Flutter
}
& (Join-Path $PSScriptRoot 'package_release.ps1') @packageArguments

$outputDirectory = Join-Path $projectRoot 'build\github-release'
$expectedAssets = [System.Collections.Generic.List[string]]::new()
if ($Platform -in @('all', 'windows')) {
    $expectedAssets.Add('Note-and-Note-Windows.zip')
    $expectedAssets.Add('Note-and-Note-Windows.zip.sha256')
}
if ($Platform -in @('all', 'android')) {
    $expectedAssets.Add('Note-and-Note-Android.apk')
    $expectedAssets.Add('Note-and-Note-Android.apk.sha256')
}

$assetPaths = [System.Collections.Generic.List[string]]::new()
foreach ($assetName in $expectedAssets) {
    $assetPath = Join-Path $outputDirectory $assetName
    if (-not (Test-Path -LiteralPath $assetPath -PathType Leaf)) {
        throw "缺少发布资产：$assetPath"
    }
    $assetPaths.Add($assetPath)

    if (-not $assetName.EndsWith(
            '.sha256',
            [StringComparison]::OrdinalIgnoreCase
        )) {
        continue
    }
    $checksumLine = Get-Content -LiteralPath $assetPath |
        Where-Object { $_.Trim().Length -gt 0 } |
        Select-Object -First 1
    if ($checksumLine -notmatch '^([0-9A-Fa-f]{64})  (.+)$') {
        throw "校验文件格式无效：$assetPath"
    }
    $expectedHash = $Matches[1].ToLowerInvariant()
    $recordedName = $Matches[2]
    $payloadName = $assetName.Substring(
        0,
        $assetName.Length - '.sha256'.Length
    )
    if ($recordedName -ne $payloadName) {
        throw "校验文件指向了错误文件：$assetPath"
    }
    $payloadPath = Join-Path $outputDirectory $payloadName
    if (-not (Test-Path -LiteralPath $payloadPath -PathType Leaf)) {
        throw "校验文件缺少对应安装包：$payloadPath"
    }
    $actualHash = (
        Get-FileHash -LiteralPath $payloadPath -Algorithm SHA256
    ).Hash.ToLowerInvariant()
    if ($actualHash -ne $expectedHash) {
        throw "发布资产校验失败：$payloadPath"
    }
}

if ([string]::IsNullOrWhiteSpace($Title)) {
    $Title = "Note and Note v$releaseVersion"
}

$createArguments = @(
    'release',
    'create',
    $tag
) + $assetPaths.ToArray() + @(
    '--repo',
    $Repository,
    '--target',
    $TargetBranch,
    '--title',
    $Title,
    '--notes',
    $Notes
)
$createOutput = @(& gh @createArguments)
if ($LASTEXITCODE -ne 0) {
    throw "创建正式发布失败：$tag"
}
$releaseUrl = [string]($createOutput | Select-Object -Last 1)

$verifiedRelease = $null
for ($attempt = 1; $attempt -le 6; $attempt++) {
    $candidate = Get-LatestOfficialRelease $Repository
    if ($null -ne $candidate -and
        [string]$candidate.tag_name -eq $tag) {
        $verifiedRelease = $candidate
        break
    }
    if ($attempt -lt 6) {
        Start-Sleep -Seconds 5
    }
}
if ($null -eq $verifiedRelease) {
    throw "发布已创建，但 /releases/latest 未返回 $tag：$releaseUrl"
}
if ([bool]$verifiedRelease.draft -or
    [bool]$verifiedRelease.prerelease) {
    throw "发布状态不是正式版：$releaseUrl"
}

$remoteAssets = @{}
foreach ($asset in @($verifiedRelease.assets)) {
    $remoteAssets[[string]$asset.name] = $asset
}
foreach ($assetName in $expectedAssets) {
    if (-not $remoteAssets.ContainsKey($assetName)) {
        throw "正式发布缺少资产：$assetName"
    }
    $localFile = Get-Item -LiteralPath (Join-Path $outputDirectory $assetName)
    if ([int64]$remoteAssets[$assetName].size -ne [int64]$localFile.Length) {
        throw "正式发布资产大小不一致：$assetName"
    }
}

$finalUrl = [string]$verifiedRelease.html_url
if ([string]::IsNullOrWhiteSpace($finalUrl)) {
    $finalUrl = $releaseUrl
}
Write-Host (
    "正式发布已验证：$tag（$releaseVersion+$buildNumber），$finalUrl"
)
