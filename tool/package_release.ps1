[CmdletBinding()]
param(
    [ValidateSet('all', 'windows', 'android')]
    [string]$Platform = 'all',
    [string]$Flutter = '',
    [string]$WindowsDelivery = '',
    [switch]$SkipDelivery
)

$ErrorActionPreference = 'Stop'
$utf8Encoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = $utf8Encoding
[Console]::OutputEncoding = $utf8Encoding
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

function Get-FullDirectoryPath([string]$Path) {
    return [System.IO.Path]::GetFullPath($Path).TrimEnd(
        [char[]]@(
            [System.IO.Path]::DirectorySeparatorChar,
            [System.IO.Path]::AltDirectorySeparatorChar
        )
    )
}

function Test-ChildPath([string]$Path, [string]$ParentPath) {
    $fullPath = Get-FullDirectoryPath $Path
    $fullParent = Get-FullDirectoryPath $ParentPath
    $prefix = $fullParent + [System.IO.Path]::DirectorySeparatorChar
    return $fullPath.StartsWith(
        $prefix,
        [StringComparison]::OrdinalIgnoreCase
    )
}

function Copy-DirectoryTree(
    [string]$SourceDirectory,
    [string]$DestinationDirectory
) {
    $source = Get-FullDirectoryPath $SourceDirectory
    $destination = Get-FullDirectoryPath $DestinationDirectory
    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    Get-ChildItem -LiteralPath $source -Force | ForEach-Object {
        $target = Join-Path $destination $_.Name
        if ($_.PSIsContainer) {
            Copy-DirectoryTree -SourceDirectory $_.FullName `
                -DestinationDirectory $target
        } else {
            Copy-Item -LiteralPath $_.FullName -Destination $target -Force
        }
    }
}

function Assert-FileManifest(
    [string]$SourceDirectory,
    [string]$DestinationDirectory
) {
    $source = Get-FullDirectoryPath $SourceDirectory
    $destination = Get-FullDirectoryPath $DestinationDirectory
    Get-ChildItem -LiteralPath $source -Recurse -File -Force |
        ForEach-Object {
            $relativePath = $_.FullName.Substring($source.Length).TrimStart('\')
            $copiedPath = Join-Path $destination $relativePath
            if (-not (Test-Path -LiteralPath $copiedPath -PathType Leaf)) {
                throw "交付目录缺少文件：$relativePath"
            }
            $sourceHash = (
                Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256
            ).Hash
            $copiedHash = (
                Get-FileHash -LiteralPath $copiedPath -Algorithm SHA256
            ).Hash
            if ($sourceHash -ne $copiedHash) {
                throw "交付文件校验失败：$relativePath"
            }
        }
}

function Assert-DeliveryTargetClosed([string]$TargetDirectory) {
    $target = Get-FullDirectoryPath $TargetDirectory
    $prefix = $target + [System.IO.Path]::DirectorySeparatorChar
    $running = @(
        Get-CimInstance Win32_Process | Where-Object {
            $executablePath = $_.ExecutablePath
            -not [string]::IsNullOrWhiteSpace($executablePath) -and
                $executablePath.StartsWith(
                    $prefix,
                    [StringComparison]::OrdinalIgnoreCase
                )
        }
    )
    if ($running.Count -gt 0) {
        $details = (
            $running |
                ForEach-Object { "$($_.Name) (PID $($_.ProcessId))" }
        ) -join ', '
        throw "目标程序正在运行，请先关闭：$details"
    }
}

function Remove-DirectoryTreeInside(
    [string]$Directory,
    [string]$ParentDirectory
) {
    $directoryPath = Get-FullDirectoryPath $Directory
    $parentPath = Get-FullDirectoryPath $ParentDirectory
    if (-not (Test-ChildPath $directoryPath $parentPath)) {
        throw "拒绝清理交付父目录之外的路径：$directoryPath"
    }
    if (Test-Path -LiteralPath $directoryPath) {
        Remove-Item -LiteralPath $directoryPath -Recurse -Force
    }
}

function Update-WindowsDelivery(
    [string]$SourceDirectory,
    [string]$TargetDirectory
) {
    $source = Get-FullDirectoryPath $SourceDirectory
    $target = Get-FullDirectoryPath $TargetDirectory
    $parent = [System.IO.Path]::GetDirectoryName($target)
    $leaf = [System.IO.Path]::GetFileName($target)
    if ([string]::IsNullOrWhiteSpace($parent) -or
        [string]::IsNullOrWhiteSpace($leaf)) {
        throw "Windows 交付目录无效：$TargetDirectory"
    }

    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    Assert-DeliveryTargetClosed $target
    $hadTarget = Test-Path -LiteralPath $target
    if ($hadTarget -and
        -not (Test-Path -LiteralPath $target -PathType Container)) {
        throw "Windows 交付目标不是目录：$target"
    }

    $token = [Guid]::NewGuid().ToString('N')
    $staging = Join-Path $parent ".$leaf.staging-$token"
    $backup = Join-Path $parent ".$leaf.backup-$token"
    try {
        New-Item -ItemType Directory -Path $staging | Out-Null
        if ($hadTarget) {
            Copy-DirectoryTree -SourceDirectory $target `
                -DestinationDirectory $staging
        }
        Copy-DirectoryTree -SourceDirectory $source `
            -DestinationDirectory $staging
        Assert-FileManifest -SourceDirectory $source `
            -DestinationDirectory $staging
        Assert-DeliveryTargetClosed $target

        if ($hadTarget) {
            Move-Item -LiteralPath $target -Destination $backup
            try {
                Move-Item -LiteralPath $staging -Destination $target
            } catch {
                $swapError = $_.Exception.Message
                try {
                    if ((Test-Path -LiteralPath $backup) -and
                        -not (Test-Path -LiteralPath $target)) {
                        Move-Item -LiteralPath $backup -Destination $target
                    }
                } catch {
                    throw "安装目录切换失败，且无法恢复原目录。备份位于 $backup。" +
                        "切换错误：$swapError；回滚错误：$($_.Exception.Message)"
                }
                throw "安装目录切换失败，已恢复原目录：$swapError"
            }
        } else {
            Move-Item -LiteralPath $staging -Destination $target
        }

        if ($hadTarget -and (Test-Path -LiteralPath $backup)) {
            try {
                Remove-DirectoryTreeInside $backup $parent
            } catch {
                Write-Warning "旧版本备份未能清理：$backup。$($_.Exception.Message)"
            }
        }
    } catch {
        if (Test-Path -LiteralPath $staging) {
            try {
                Remove-DirectoryTreeInside $staging $parent
            } catch {
                Write-Warning "临时交付目录未能清理：$staging。$($_.Exception.Message)"
            }
        }
        throw
    }
}

$flutterPath = Resolve-FlutterPath
$versionLine = Select-String -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+[0-9]+$'
if ($null -eq $versionLine) {
    throw 'pubspec.yaml 中缺少有效的 version: x.y.z+n'
}
$releaseVersion = $versionLine.Matches[0].Groups[1].Value
$outputDirectory = Join-Path $projectRoot 'build\github-release'
# 每次打包都清空输出目录，避免残留上一版本或其他平台的资产。
if (Test-Path -LiteralPath $outputDirectory) {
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
                Update-WindowsDelivery -SourceDirectory $windowsRelease `
                    -TargetDirectory $deliveryTarget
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

Write-Host "GitHub Release 资产位于：$outputDirectory"

if ($deliveryIssues.Count -gt 0) {
    Write-Warning 'GitHub Release 资产已生成，但本机交付存在待处理项：'
    foreach ($issue in $deliveryIssues) {
        Write-Warning "- $issue"
    }
    throw '本机交付未完成，GitHub Release 资产不受影响，请修复上述问题后重试。'
}
