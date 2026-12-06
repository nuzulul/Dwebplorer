<# :launcher
@ECHO OFF

rem #####################################################################################
rem ### Start PWSH or POWERSHELL
rem #####################################################################################
where /q pwsh
if %errorlevel% equ 0 (
    set "PS_CMD=pwsh"
    goto main
)

where /q powershell
if %errorlevel% equ 0 (
    set "PS_CMD=powershell"
    goto main
) else (
    echo Neither pwsh nor powershell was found.
    exit /b 1
)

:main

echo ####################################################################################
echo # Dwebplorer                                                                       #
echo # A native browser for p2p decentralized website                                   #
echo # https://nuzulul.github.io/Dwebplorer/                                            #
echo ####################################################################################

start "" %PS_CMD% -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -Command "$raw = Get-Content -Path \"%~f0\" -Encoding UTF8 -Raw;$com = $raw.Replace(\"#ScriptFileData#\", \"%~f0\");$pattern = [regex]\"#ArgumentData#\";$com = $pattern.Replace($com, \"%1\",2);Invoke-Expression \"$com\";"
EXIT /B %errorlevel%
:endlauncher #>

#########################################################################################
### Data Variable
#########################################################################################
param (
    [string]$ParamData
)
$ScriptFileData = "#ScriptFileData#"
$ArgumentData = "#ArgumentData#"
$VersionData = "0.0.1"

$AppName = "Dwebplorer"
$AppDescription = "Dwebplorer - A native browser for p2p decentralized website"
$AppIcon = "C:\Windows\System32\Shell32.dll,014"
$AppIconPath = "C:\Windows\System32\Shell32.dll"
$AppIconIndex = 014
$AppFolder = "$($env:LOCALAPPDATA)\narojilstudio\Dwebplorer"
$AppFile = "$($AppFolder)\Dwebplorer.bat"
$VersionFile = "$($AppFolder)\Dwebplorer.version"
$MenuFolder = "$($env:APPDATA)\Microsoft\Windows\Start Menu\Programs\Dwebplorer"
$ShortcutOpen = "$($MenuFolder)\Dwebplorer.lnk"
$ShortcutDesktop = "$($env:USERPROFILE)\desktop\Dwebplorer.lnk"
$ShortcutUninstall = "$($MenuFolder)\Uninstall-Dwebplorer.lnk"
$ShellFileName = [System.IO.Path]::GetFileName((Get-Process -Id $PID).Path)
$ShortcutWindowStyle = 7

#########################################################################################
### (20261206) Icon Extractor
#########################################################################################
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public class IconExtractor {
    [DllImport("shell32.dll", EntryPoint = "ExtractIconExW", CharSet = CharSet.Unicode)]
    public static extern int ExtractIconEx(string lpszFile, int nIconIndex, IntPtr[] phiconLarge, IntPtr[] phiconSmall, int nIcons);
}
"@

function Get-ShellIcon {
    param([int]$Index)
    $large = New-Object IntPtr[] 1
    $small = New-Object IntPtr[] 1
    [IconExtractor]::ExtractIconEx("shell32.dll", $Index, $large, $small, 1) | Out-Null
    
    if ($large[0] -ne [IntPtr]::Zero) {
        return [System.Drawing.Icon]::FromHandle($large[0])
    }
    return $null
}

#########################################################################################
### (20261206) Shortcut Creator
#########################################################################################
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Text;

public static class ShortcutCreator
{
    [ComImport, Guid("00021401-0000-0000-C000-000000000046")]
    internal class ShellLink { }

    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")]
    internal interface IShellLinkW
    {
        void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszFile, int cchMaxPath, IntPtr pfd, int fFlags);
        void GetIDList(out IntPtr ppidl);
        void SetIDList(IntPtr pidl);
        void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszName, int cchMaxName);
        void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string pszName);
        void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszDir, int cchMaxPath);
        void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string pszDir);
        void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszArgs, int cchMaxPath);
        void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string pszArgs);
        void GetHotkey(out short pwHotkey);
        void SetHotkey(short wHotkey);
        void GetShowCmd(out int piShowCmd);
        void SetShowCmd(int iShowCmd);
        void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszIconPath, int cchIconPath, out int piIcon);
        void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string pszIconPath, int iIcon);
        void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string pszPathRel, int dwReserved);
        void Resolve(IntPtr hwnd, int fFlags);
        void SetPath([MarshalAs(UnmanagedType.LPWStr)] string pszFile);
    }



    public static void Create(string shortcutPath, string targetPath, string argsInput = "", string iconPath = "", int iconIndex = 0, int windowStyle = 1, string descriptionInput = null )
    {
        IShellLinkW link = (IShellLinkW)new ShellLink();
        link.SetPath(targetPath);
        link.SetArguments(argsInput);
        link.SetIconLocation(iconPath,iconIndex);
        link.SetShowCmd(windowStyle);
        link.SetDescription(descriptionInput);

        IPersistFile file = (IPersistFile)link;
        file.Save(shortcutPath, false);
    }
}

"@

function Create-Shortcut {
    param(
            [string]$shortcutPath,
            [string]$targetPath,
            [string]$argsInput = "",
            [string]$iconPath = "",
            [int]$iconIndex = 0,
            [int]$windowStyle = 1,
            [string]$descriptionInput = $null
          )

    [ShortcutCreator]::Create($shortcutPath, $targetPath, $argsInput, $iconPath, $iconIndex, $windowStyle, $descriptionInput) | Out-Null

    return $null
}

#########################################################################################
### (20261206) Uninstallation
#########################################################################################
if($ArgumentData -eq "-uninstall")
{
    $scripturl = $null
    
    if($ScriptFileData -eq "#ScriptFileData#")
    {
        $scripturl = $AppFile
    }
    else
    {
        $scripturl = $ScriptFileData
    }
    
    $UninstallScriptFile = "$($env:TEMP)\Dwebplorer.bat"  

    Copy-Item $scripturl $env:TEMP -Force

    Start-Process -FilePath $UninstallScriptFile -ArgumentList "-uninstallnext" -WindowStyle Hidden
    exit
}

if($ArgumentData -eq "-uninstallnext")
{
        
        Remove-Item -Path $MenuFolder -Recurse -Force
        Remove-Item $AppFile -Force
        Remove-Item $VersionFile -Force
        Remove-Item $ShortcutDesktop -Force
        if(!(Test-Path $AppFile -PathType Leaf) -and !(Test-Path $VersionFile -PathType Leaf) -and !(Test-Path $MenuFolder -PathType Container) -and !(Test-Path $ShortcutDesktop -PathType Leaf) )
        {
              [System.Windows.Forms.MessageBox]::Show('Uninstall Success','Dwebplorer')
        }
        else
        {
              [System.Windows.Forms.MessageBox]::Show('Uninstall Failed','Dwebplorer')
        }
        exit
}

#########################################################################################
### (20261206) URL Scheme Registration
#########################################################################################
function URL-Scheme-Registration
{
    param (
        [string]$ProtocolName
    )

    $BaseKey = "HKCU:\Software\Classes\$ProtocolName"
    New-Item -Path $BaseKey -Force | Out-Null
    Set-ItemProperty -Path $BaseKey -Name "(Default)" -Value "URL:$ProtocolName Protocol"
    New-ItemProperty -Path $BaseKey -Name "URL Protocol" -Value "" -PropertyType String -Force | Out-Null
    $CommandKey = "$BaseKey\shell\open\command"
    New-Item -Path $CommandKey -Force | Out-Null
    $Command = "`"powershell.exe`" -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -Command `"`$raw = Get-Content -Path `\`""+$AppFile+"`\`" -Encoding UTF8 -Raw;`$raw = `$raw -replace `\`"#ArgumentData#`\`",`\`"%1`\`";Invoke-Expression `\`"`$raw`\`";`""
    Set-ItemProperty -Path $CommandKey -Name "(Default)" -Value $Command        
}

#########################################################################################
### (20261206) Installation
#########################################################################################
function Install-App
{
    if(Test-Path $ScriptFileData -PathType Leaf)
    {
        # URL Handler
        URL-Scheme-Registration -ProtocolName "ipfs"
        URL-Scheme-Registration -ProtocolName "ipns"
        URL-Scheme-Registration -ProtocolName "gossipsub"
        
        # Copy script
        New-Item -ItemType Directory -Path $AppFolder -Force | Out-Null
        Copy-Item $ScriptFileData $AppFolder -Force
        Set-Content -Path $VersionFile -Value $VersionData
        
        # Create shortcut
        New-Item -ItemType Directory -Path $MenuFolder -Force | Out-Null
        
        # Shortcut Program Menu
        $ShortcutArguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -Command "$raw = Get-Content -Path \"'+$AppFile+'\" -Encoding UTF8 -Raw; Invoke-Expression \"$raw\";"'
        Create-Shortcut $ShortcutOpen $ShellFileName $ShortcutArguments $AppIconPath $AppIconIndex $ShortcutWindowStyle $AppDescription
        
        # Shortcut Desktop
        $ShortcutArguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -Command "$raw = Get-Content -Path \"'+$AppFile+'\" -Encoding UTF8 -Raw; Invoke-Expression \"$raw\";"'
        Create-Shortcut $ShortcutDesktop $ShellFileName $ShortcutArguments $AppIconPath $AppIconIndex $ShortcutWindowStyle $AppDescription
        
        # Shortcut Uninstall
        $ShortcutArguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -Command "$raw = Get-Content -Path \"'+$AppFile+'\" -Encoding UTF8 -Raw;$raw = $raw -replace \"#ArgumentData#\",\"-uninstall\"; Invoke-Expression \"$raw\";"'
        Create-Shortcut $ShortcutUninstall $ShellFileName $ShortcutArguments $AppIconPath $AppIconIndex $ShortcutWindowStyle $AppDescription

    }
}

# Check if installation exist
if((Test-Path $AppFile -PathType Leaf) -and (Test-Path $VersionFile -PathType Leaf))
{
    $version = Get-Content -Path $VersionFile
    if($version -ne $VersionData)
    {
        # Check if new version
        if([version]$VersionData -gt [version]$version)
        {
            Install-App
        }

    }
}
else
{
    Install-App
}

#########################################################################################
### Main Program
#########################################################################################
Add-Type -AssemblyName System.Windows.Forms;
$form = New-Object System.Windows.Forms.Form;
$form.Text = 'Dwebplorer';
$form.Size = New-Object System.Drawing.Size(300,200);
$form.StartPosition = 'CenterScreen';
$form.Icon = Get-ShellIcon -Index 014
$button = New-Object System.Windows.Forms.Button;
$button.Text = 'Klik Saya';
$button.Size = New-Object System.Drawing.Size(120,40);
$button.Location = New-Object System.Drawing.Point(80,60);
$button.Add_Click({[System.Windows.Forms.MessageBox]::Show($ShellFileName+':'+$ScriptFileData+':'+$ArgumentData+':'+$ParamData,'Pesan')});
$form.Controls.Add($button);
[void]$form.ShowDialog()