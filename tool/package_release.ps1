[CmdletBinding()]
param(
    [ValidateSet('all', 'windows', 'android')]
    [string]$Platform = 'all',
    [string]$Flutter = '',
    [string]$WindowsDelivery = '',
    [switch]$SkipDelivery
)

$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location -LiteralPath $projectRoot

function Resolve-FlutterPath {
    if (-not [string]::IsNullOrWhiteSpace($Flutter)) {
        if (-not (Test-Path -LiteralPath $Flutter)) {
            throw "找不到 Flutter：$Flutter"
        }
        return (Resolve-Path -LiteralPath $Flutter).Path
    }
    $command = Get-Command flutter.bat -ErrorAction SilentlyContinue
    if ($null -ne $command) {
        return $command.Source
    }
    throw '找不到 flutter.bat，请通过 -Flutter 指定路径'
}

function Write-Checksum([string]$FilePath) {
    $hash = (Get-FileHash -LiteralPath $FilePath -Algorithm SHA256).Hash.ToLowerInvariant()
    $fileName = Split-Path -Leaf $FilePath
    Set-Content -LiteralPath "$FilePath.sha256" -Value "$hash  $fileName" -Encoding ascii
}

$flutterPath = Resolve-FlutterPath
$versionLine = Select-String -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+[0-9]+$'
if ($null -eq $versionLine) {
    throw 'pubspec.yaml 中缺少有效的 version: x.y.z+n'
}
$releaseVersion = $versionLine.Matches[0].Groups[1].Value
$outputDirectory = Join-Path $projectRoot 'build\github-release'
if ($Platform -eq 'all' -and (Test-Path -LiteralPath $outputDirectory)) {
    $resolvedOutput = (Resolve-Path -LiteralPath $outputDirectory).Path
    $expectedPrefix = $projectRoot.TrimEnd('\') + '\'
    if (-not $resolvedOutput.StartsWith($expectedPrefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "拒绝清理项目目录之外的路径：$resolvedOutput"
    }
    Remove-Item -LiteralPath $resolvedOutput -Recurse -Force
}
New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
$deliveryIssues = [System.Collections.Generic.List[string]]::new()

if ($Platform -in @('all', 'windows')) {
    Write-Host '构建 Windows 发布版...'
    & $flutterPath build windows --release "--dart-define=APP_VERSION=$releaseVersion"
    if ($LASTEXITCODE -ne 0) {
        throw "Windows 构建失败，退出码 $LASTEXITCODE"
    }
    $windowsRelease = Join-Path $projectRoot 'build\windows\x64\runner\Release'
    $windowsZip = Join-Path $outputDirectory 'Note-and-Note-Windows.zip'
    Compress-Archive -Path (Join-Path $windowsRelease '*') -DestinationPath $windowsZip -CompressionLevel Optimal -Force
    Write-Checksum $windowsZip

    Write-Host "Windows 更新包：$windowsZip"
}

if ($Platform -in @('all', 'android')) {
    Write-Host '构建 Android 发布版...'
    & $flutterPath build apk --release "--dart-define=APP_VERSION=$releaseVersion"
    if ($LASTEXITCODE -ne 0) {
        throw "Android 构建失败，退出码 $LASTEXITCODE"
    }
    $apkSource = Join-Path $projectRoot 'build\app\outputs\flutter-apk\app-release.apk'
    $apkOutput = Join-Path $outputDirectory 'Note-and-Note-Android.apk'
    Copy-Item -LiteralPath $apkSource -Destination $apkOutput -Force
    Write-Checksum $apkOutput

    Write-Host "Android 更新包：$apkOutput"
}

if (-not $SkipDelivery) {
    if ($Platform -in @('all', 'windows')) {
        $deliveryTarget = $WindowsDelivery
        if ([string]::IsNullOrWhiteSpace($deliveryTarget)) {
            $deliveryTarget = $env:NOTE_AND_NOTE_WINDOWS_DELIVERY
        }
        if ([string]::IsNullOrWhiteSpace($deliveryTarget)) {
            $message = '未配置 Windows 本机交付目录，跳过本机同步（可用 -WindowsDelivery 或 NOTE_AND_NOTE_WINDOWS_DELIVERY 指定）'
            Write-Warning $message
            $deliveryIssues.Add($message)
        } else {
            try {
                New-Item -ItemType Directory -Path $deliveryTarget -Force | Out-Null
                Copy-Item -Path (Join-Path $windowsRelease '*') -Destination $deliveryTarget -Recurse -Force
                Write-Host "Windows 已更新到：$deliveryTarget"
            } catch {
                $message = "Windows 本机交付失败：$($_.Exception.Message)"
                Write-Warning $message
                $deliveryIssues.Add($message)
            }
        }
    }

    if ($Platform -in @('all', 'android')) {
        try {
            $desktop = [Environment]::GetFolderPath('Desktop')
            Copy-Item -LiteralPath $apkOutput -Destination (Join-Path $desktop 'Note-and-Note-Android.apk') -Force
            Write-Host 'Android 安装包已复制到桌面'
        } catch {
            $message = "Android 桌面复制失败：$($_.Exception.Message)"
            Write-Warning $message
            $deliveryIssues.Add($message)
        }
    }
} else {
    Write-Host '已跳过本机交付复制'
}

if ($deliveryIssues.Count -gt 0) {
    Write-Warning 'GitHub Release 资产已生成，但本机交付存在待处理项：'
    foreach ($issue in $deliveryIssues) {
        Write-Warning "- $issue"
    }
}

Write-Host "GitHub Release 资产位于：$outputDirectory"
