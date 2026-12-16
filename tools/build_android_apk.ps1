<#
.SYNOPSIS
  Script de build reproduzivel do APK de desenvolvimento do NEXUS AR (Godot 4.7.2 + Android SDK 36 + JDK 17).
.DESCRIPTION
  Configura caminhos locais do SDK/JDK/debug keystore apenas no editor_settings do usuario
  (mantendo export_presets.cfg livre de segredos), instala o template Gradle oficial do Godot 4.7.2,
  integra o plugin nativo Kotlin NexusAndroidBridge e exporta builds/nexus-ar-dev.apk.
#>
param(
    [string]$GodotConsole = "$env:LOCALAPPDATA\NexusToolchain\godot\Godot_v4.7.2-stable_win64_console.exe",
    [string]$AndroidSdk   = "$env:LOCALAPPDATA\NexusToolchain\android-sdk",
    [string]$JavaHome     = "C:\Program Files\Microsoft\jdk-17.0.21.21-hotspot",
    [string]$DebugKeystore = "$env:LOCALAPPDATA\NexusToolchain\debug.keystore",
    [string]$ProjectRoot  = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"
Write-Output "=== NEXUS AR - BUILD REPRODUZIVEL ANDROID APK ==="
Write-Output "Projeto: $ProjectRoot"
Write-Output "Godot:   $GodotConsole"
Write-Output "SDK:     $AndroidSdk"
Write-Output "JDK:     $JavaHome"

if (-not (Test-Path $GodotConsole)) { throw "Godot console nao encontrado em: $GodotConsole" }
if (-not (Test-Path $AndroidSdk))   { throw "Android SDK nao encontrado em: $AndroidSdk" }
if (-not (Test-Path $JavaHome))     { throw "JDK 17 nao encontrado em: $JavaHome" }
if (-not (Test-Path $DebugKeystore)) { throw "Debug keystore nao encontrado em: $DebugKeystore" }

$env:ANDROID_HOME = $AndroidSdk
$env:ANDROID_SDK_ROOT = $AndroidSdk
$env:JAVA_HOME = $JavaHome

# 1. Configure Godot 4.7 editor_settings cleanly via env vars (zero secrets in project files)
$edSettings = "$env:APPDATA\Godot\editor_settings-4.7.tres"
if (Test-Path $edSettings) {
    $lines = Get-Content $edSettings
    $sdkEsc = $AndroidSdk.Replace('\', '/')
    $jdkEsc = $JavaHome.Replace('\', '/')
    $ksEsc  = $DebugKeystore.Replace('\', '/')
    $map = @{
        'export/android/android_sdk_path' = "export/android/android_sdk_path = `"$sdkEsc`""
        'export/android/java_sdk_path'    = "export/android/java_sdk_path = `"$jdkEsc`""
        'export/android/debug_keystore'   = "export/android/debug_keystore = `"$ksEsc`""
        'export/android/debug_keystore_user' = 'export/android/debug_keystore_user = "androiddebugkey"'
        'export/android/debug_keystore_pass' = 'export/android/debug_keystore_pass = "android"'
    }
    $found = @{}
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($ln in $lines) {
        $replaced = $false
        foreach ($k in $map.Keys) {
            if ($ln -match "^$([regex]::Escape($k))\s*=") {
                $out.Add($map[$k])
                $found[$k] = $true
                $replaced = $true
                break
            }
        }
        if (-not $replaced) { $out.Add($ln) }
    }
    foreach ($k in $map.Keys) {
        if (-not $found.ContainsKey($k)) { $out.Add($map[$k]) }
    }
    Set-Content -Path $edSettings -Value $out -Encoding UTF8
    Write-Output "Updated editor_settings-4.7.tres cleanly."
}

# 2. Extract official Godot 4.7.2 android_source.zip into res://android/build if not present
$androidBuild = Join-Path $ProjectRoot "android\build"
$srcZip = "$env:APPDATA\Godot\export_templates\4.7.2.stable\android_source.zip"
if (-not (Test-Path "$androidBuild\build.gradle")) {
    Write-Output "Extraindo template Gradle oficial Godot 4.7.2..."
    New-Item -ItemType Directory -Force -Path $androidBuild | Out-Null
    python -c "import zipfile; zipfile.ZipFile(r'$srcZip').extractall(r'$androidBuild')"
}
Set-Content -Path (Join-Path $ProjectRoot "android\.gdignore") -Value "" -NoNewline
Set-Content -Path (Join-Path $ProjectRoot "android\.build_version") -Value "4.7.2.stable" -NoNewline
Set-Content -Path (Join-Path $androidBuild ".build_version") -Value "4.7.2.stable" -NoNewline

# 3. Integrate Kotlin NexusAndroidBridge plugin source into Gradle build & AndroidManifest
$staleCom = Join-Path $androidBuild "src\com"
if (Test-Path $staleCom) { Remove-Item -Recurse -Force $staleCom }
$ktDestDir = Join-Path $androidBuild "src\main\java\com\nexusar\bridge"
New-Item -ItemType Directory -Force -Path $ktDestDir | Out-Null
Copy-Item (Join-Path $ProjectRoot "android_plugins\nexus_android_bridge\src\main\java\com\nexusar\bridge\NexusAndroidBridge.kt") $ktDestDir -Force
$manifestPath = Join-Path $androidBuild "src\main\AndroidManifest.xml"
$manTxt = Get-Content -Path $manifestPath -Raw -Encoding UTF8
$metaLine = '        <meta-data android:name="org.godotengine.plugin.v2.NexusAndroidBridge" android:value="com.nexusar.bridge.NexusAndroidBridge" />'
if ($manTxt -notmatch 'NexusAndroidBridge') {
    $manTxt = $manTxt.Replace('</application>', "$metaLine`r`n    </application>")
    Set-Content -Path $manifestPath -Value $manTxt -Encoding UTF8 -NoNewline
    Write-Output "Registered NexusAndroidBridge v2 plugin in src/main/AndroidManifest.xml"
}

# 4. Run Godot 4.7.2 headless export to builds/nexus-ar-dev.apk
$apkOut = Join-Path $ProjectRoot "builds\nexus-ar-dev.apk"
New-Item -ItemType Directory -Force -Path (Split-Path $apkOut) | Out-Null
if (Test-Path $apkOut) { Remove-Item -Force $apkOut }

Write-Output "Exportando APK com Godot 4.7.2 + Gradle..."
& $GodotConsole --headless --path $ProjectRoot --export-debug "Android" $apkOut
$rc = $LASTEXITCODE
Write-Output "Godot export exit code: $rc"
if ($rc -ne 0 -or -not (Test-Path $apkOut)) {
    throw "Falha na compilacao do APK (exit=$rc)."
}
$info = Get-Item $apkOut
Write-Output "=== APK COMPILADO COM SUCESSO: $($info.FullName) ($([math]::Round($info.Length/1MB, 2)) MB) ==="
