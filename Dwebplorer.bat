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
echo # A Truly Decentralized P2P Web Browser                                            #
echo # MIT License                                                                      #
echo # Copyright (c) 2026 Nuzulul Zulkarnain                                            #
echo # https://nuzulul.github.io/Dwebplorer/                                            #
echo ####################################################################################

start "" %PS_CMD% -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -Command "$raw = Get-Content -Path \"%~f0\" -Encoding UTF8 -Raw;$com = $raw.Replace(\"#ScriptFileData#\", \"%~f0\");$pattern = [regex]\"#ArgumentData#\";$com = $pattern.Replace($com, \"%1\",2);Invoke-Expression \"$com\";"
EXIT /B %errorlevel%
:endlauncher #>

#########################################################################################
### (20261206) Data Variable
#########################################################################################
param (
    [string]$ParamData
)
$ScriptFileData = "#ScriptFileData#"
$ArgumentData = "#ArgumentData#"
$VersionData = "0.0.2"

$AppName = "Dwebplorer"
$AppDescription = "Dwebplorer - A Truly Decentralized P2P Web Browser"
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
### (20261217) Detect OS
#########################################################################################

if ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop') {
    Write-Output "Windows"
}
else
{
    # Not Windows
    Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show("Operating System is not supported");
    exit
}

#########################################################################################
### (20261208) Detect if instance already exist
#########################################################################################
$AppId = 'Dwebplorer'
$CreatedNew = $false
$script:SingleInstanceEvent = New-Object Threading.EventWaitHandle $true, ([Threading.EventResetMode]::ManualReset), "Local\$AppID", ([ref] $CreatedNew)
if( -not $CreatedNew ) {
    # Read saved port and make request
    $RegPath = "HKCU:\Software\Dwebplorer"
    $Port = $null
    $Url = $null
    if (Test-Path $RegPath) {
        $Config = Get-ItemProperty -Path $RegPath
        $Port = $Config.Port
        $Url = $Config.Url
    }
    
    if($Url)
    {
        $Uri = "http://message.server.localhost/?url="+$Url
        $Proxy = "http://127.0.0.1:"+$Port
        Invoke-WebRequest -Uri $Uri -Proxy $Proxy
        
        $KeyPath = "HKCU:\Software\Dwebplorer"
        $ValueName = "Url"
        if (Get-ItemProperty -Path $KeyPath -Name $ValueName -ErrorAction SilentlyContinue) {
            Remove-ItemProperty -Path $KeyPath -Name $ValueName -Force
        }
    }
        
    return
    exit
} 


#########################################################################################
### (20261206) Icon Extractor
#########################################################################################
Add-Type -AssemblyName System.Drawing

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
### (20261216) Nostr Event Verifier Definition
#########################################################################################

if ($PSVersionTable.PSEdition -eq 'Desktop') {
    # PowerShell 5.1 (.NET Framework)
    Add-Type -AssemblyName System.Numerics
}
elseif ($PSVersionTable.PSEdition -eq 'Core') {
    # PowerShell 7+ (.NET Core / .NET 8+)
    Add-Type -AssemblyName System.Runtime.Numerics
}


# BIP340 Schnorr secp256k1
$bip340Code = @"
using System;
using System.Globalization;
using System.Numerics;
using System.Security.Cryptography;
using System.Text;

public static class Bip340Verifier
{
    // Kurva secp256k1 param
    private static readonly BigInteger P  = BigInteger.Parse("0FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F", NumberStyles.HexNumber);
    private static readonly BigInteger N  = BigInteger.Parse("0FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141", NumberStyles.HexNumber);
    private static readonly BigInteger Gx = BigInteger.Parse("079BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798", NumberStyles.HexNumber);
    private static readonly BigInteger Gy = BigInteger.Parse("0483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8", NumberStyles.HexNumber);

    private struct Point
    {
        public BigInteger X;
        public BigInteger Y;
        public bool IsInfinity;

        public Point(BigInteger x, BigInteger y)
        {
            X = x;
            Y = y;
            IsInfinity = false;
        }

        public static Point Infinity { get { return new Point { IsInfinity = true }; } }
    }

    private static BigInteger Mod(BigInteger a, BigInteger m)
    {
        BigInteger r = a % m;
        return r < 0 ? r + m : r;
    }

    private static BigInteger ModInv(BigInteger a, BigInteger m)
    {
        return BigInteger.ModPow(Mod(a, m), m - 2, m);
    }

    private static Point PointAdd(Point p1, Point p2)
    {
        if (p1.IsInfinity) return p2;
        if (p2.IsInfinity) return p1;

        if (p1.X == p2.X)
        {
            if (Mod(p1.Y + p2.Y, P) == 0) return Point.Infinity;
            // Point Doubling
            BigInteger lam = Mod((3 * p1.X * p1.X) * ModInv(2 * p1.Y, P), P);
            BigInteger x3 = Mod(lam * lam - 2 * p1.X, P);
            BigInteger y3 = Mod(lam * (p1.X - x3) - p1.Y, P);
            return new Point(x3, y3);
        }
        else
        {
            BigInteger lam = Mod((p2.Y - p1.Y) * ModInv(p2.X - p1.X, P), P);
            BigInteger x3 = Mod(lam * lam - p1.X - p2.X, P);
            BigInteger y3 = Mod(lam * (p1.X - x3) - p1.Y, P);
            return new Point(x3, y3);
        }
    }

    private static Point PointMul(BigInteger k, Point p)
    {
        Point r = Point.Infinity;
        Point addend = p;
        k = Mod(k, N);

        while (k > 0)
        {
            if (!k.IsEven) r = PointAdd(r, addend);
            addend = PointAdd(addend, addend);
            k >>= 1;
        }
        return r;
    }

    private static Point LiftX(BigInteger x)
    {
        if (x >= P) return Point.Infinity;
        BigInteger c = Mod(BigInteger.ModPow(x, 3, P) + 7, P);
        BigInteger y = BigInteger.ModPow(c, (P + 1) / 4, P);
        if (Mod(y * y, P) != c) return Point.Infinity;
        if (!y.IsEven) y = P - y; // BIP340 mensyaratkan Y genap
        return new Point(x, y);
    }

    private static BigInteger BytesToBigInt(byte[] bytes)
    {
        // BigInteger .NET using Little-Endian, convert from Big-Endian
        byte[] le = new byte[bytes.Length + 1];
        for (int i = 0; i < bytes.Length; i++)
            le[bytes.Length - 1 - i] = bytes[i];
        return new BigInteger(le);
    }

    private static byte[] BigIntTo32Bytes(BigInteger val)
    {
        byte[] le = val.ToByteArray();
        byte[] be = new byte[32];
        int len = Math.Min(le.Length, 32);
        for (int i = 0; i < len; i++)
            be[31 - i] = le[i];
        return be;
    }

    private static byte[] TaggedHash(string tag, byte[] msg)
    {
        using (SHA256 sha = SHA256.Create())
        {
            byte[] tagHash = sha.ComputeHash(Encoding.UTF8.GetBytes(tag));
            byte[] buf = new byte[tagHash.Length * 2 + msg.Length];
            Buffer.BlockCopy(tagHash, 0, buf, 0, tagHash.Length);
            Buffer.BlockCopy(tagHash, 0, buf, tagHash.Length, tagHash.Length);
            Buffer.BlockCopy(msg, 0, buf, tagHash.Length * 2, msg.Length);
            return sha.ComputeHash(buf);
        }
    }

    public static bool Verify(byte[] pubkey32, byte[] msg32, byte[] sig64)
    {
        if (pubkey32.Length != 32 || msg32.Length != 32 || sig64.Length != 64)
            return false;

        BigInteger px = BytesToBigInt(pubkey32);
        Point P_pt = LiftX(px);
        if (P_pt.IsInfinity) return false;

        byte[] rBytes = new byte[32];
        byte[] sBytes = new byte[32];
        Buffer.BlockCopy(sig64, 0, rBytes, 0, 32);
        Buffer.BlockCopy(sig64, 32, sBytes, 0, 32);

        BigInteger r = BytesToBigInt(rBytes);
        BigInteger s = BytesToBigInt(sBytes);
        if (r >= P || s >= N) return false;

        // e = int(hash_BIP0340/challenge(bytes(r) || bytes(P) || m)) mod n
        byte[] challengeInput = new byte[96];
        Buffer.BlockCopy(rBytes, 0, challengeInput, 0, 32);
        Buffer.BlockCopy(pubkey32, 0, challengeInput, 32, 32);
        Buffer.BlockCopy(msg32, 0, challengeInput, 64, 32);

        BigInteger e = Mod(BytesToBigInt(TaggedHash("BIP0340/challenge", challengeInput)), N);

        // R = s*G - e*P
        Point G = new Point(Gx, Gy);
        Point sG = PointMul(s, G);
        Point eP = PointMul(e, P_pt);
        Point negEP = new Point(eP.X, Mod(P - eP.Y, P));
        Point R = PointAdd(sG, negEP);

        if (R.IsInfinity || !R.Y.IsEven || R.X != r)
            return false;

        return true;
    }
}
"@

if ($PSVersionTable.PSEdition -eq 'Desktop') {
    # PowerShell 5.1 (.NET Framework)
    Add-Type -TypeDefinition $bip340Code -ReferencedAssemblies System.Numerics
}
elseif ($PSVersionTable.PSEdition -eq 'Core') {
    # PowerShell 7+ (.NET Core / .NET 8+)
    $cryptoAssembly = [System.Security.Cryptography.SHA256].Assembly.Location
    Add-Type -TypeDefinition $bip340Code -ReferencedAssemblies "System.Runtime.Numerics", $cryptoAssembly
}

#########################################################################################
### (20261206) Shortcut Creator
#########################################################################################
# Without VBScript that will be deprecated soon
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
### (20261206) Manual Uninstallation
#########################################################################################
if($ArgumentData -eq "-uninstall")
{
    $scripturl = $null
    
    # If contain default data mean this script run from installed script
    if($ScriptFileData -eq "#ScriptFileData#")
    {
        $scripturl = $AppFile
    }
    else
    {
        $scripturl = $ScriptFileData
    }
    
    # Create a temporary copy in temp folder ( need to evalute is this needed? )
    $UninstallScriptFile = "$($env:TEMP)\Dwebplorer.bat"  
    Copy-Item $scripturl $env:TEMP -Force

    Start-Process -FilePath $UninstallScriptFile -ArgumentList "-uninstallnext" -WindowStyle Hidden
    exit
}

# Continue the uninstallation
if($ArgumentData -eq "-uninstallnext")
{
        # Remove Uninstaller Registry
        $path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Dwebplorer"
        Remove-Item -Path $path -Recurse -Force
        
        Remove-Item -Path $MenuFolder -Recurse -Force
        Remove-Item $AppFile -Force
        Remove-Item $VersionFile -Force
        Remove-Item $ShortcutDesktop -Force
        Remove-Item -Path $AppFolder -Recurse -Force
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
    $Command = "`""+$ShellFileName+"`" -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -Command `"try{`$RegPath = `\`"HKCU:\Software\Dwebplorer`\`";if (-not (Test-Path `$RegPath)) {New-Item -Path `$RegPath -Force | Out-Null;}New-ItemProperty -Path `$RegPath -Name `\`"Url`\`" -Value %1 -PropertyType String -Force | Out-Null;`$raw = Get-Content -Path `\`""+$AppFile+"`\`" -Encoding UTF8 -Raw;`$raw = `$raw -replace `\`"#ArgumentData#`\`",`\`"%1`\`";Invoke-Expression `\`"`$raw`\`";}catch{Start-Process `\`"https://nuzulul.github.io/Dwebplorer/`\`";}`""
    Set-ItemProperty -Path $CommandKey -Name "(Default)" -Value $Command        
}

# URL Handler
URL-Scheme-Registration -ProtocolName "ipfs"
URL-Scheme-Registration -ProtocolName "ipns"
URL-Scheme-Registration -ProtocolName "pubsub"

#########################################################################################
### (20261206) Installation
#########################################################################################
function Install-App
{
    if(Test-Path $ScriptFileData -PathType Leaf)
    {
        # Copy script
        New-Item -ItemType Directory -Path $AppFolder -Force | Out-Null
        Copy-Item $ScriptFileData $AppFolder -Force
        Set-Content -Path $VersionFile -Value $VersionData
    }
    else
    {
        # Download script
        New-Item -ItemType Directory -Path $AppFolder -Force | Out-Null
        Set-Content -Path $VersionFile -Value $VersionData
        Invoke-WebRequest `
          -Uri "https://raw.githubusercontent.com/nuzulul/Dwebplorer/refs/heads/main/Dwebplorer.bat" `
          -OutFile $AppFile
    }
    
    if(Test-Path $AppFile -PathType Leaf)
    {    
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
        #Create-Shortcut $ShortcutUninstall $ShellFileName $ShortcutArguments $AppIconPath $AppIconIndex $ShortcutWindowStyle $AppDescription
        
        # Create Uninstaller Registry to get uninstallation command from registry
        $Command = "`""+$ShellFileName+"`" -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -Command `"try{`$RegPath = `\`"HKCU:`\Software`\Dwebplorer`\`";`$Uninstall = `$null;if `(Test-Path `$RegPath`) {`$Config = Get-ItemProperty -Path `$RegPath;`$Uninstall = `$Config.Uninstall;};Invoke-Expression `\`"`$Uninstall`\`";}catch{Start-Process `\`"https://nuzulul.github.io/Dwebplorer/`\`";}`""
        $path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Dwebplorer"
        New-Item -Path $path -Force | Out-Null
        New-ItemProperty -Path $path -Name "DisplayName" -Value "Dwebplorer" -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $path -Name "DisplayVersion" -Value $VersionData -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $path -Name "Publisher" -Value "Narojil Studio" -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $path -Name "DisplayIcon" -Value $AppIcon -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $path -Name "UninstallString" -Value $Command -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $path -Name "NoModify" -Value 1 -PropertyType DWord -Force | Out-Null
        New-ItemProperty -Path $path -Name "NoRepair" -Value 1 -PropertyType DWord -Force | Out-Null        

        # Create Uninstallation Command in registry
        $Uninstall = "Add-Type -AssemblyName System.Windows.Forms;`$path = `"HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Dwebplorer`";Remove-Item -Path `$path -Recurse -Force;Remove-Item -Path `""+$MenuFolder+"`" -Recurse -Force;Remove-Item `""+$AppFile+"`" -Force;Remove-Item `""+$VersionFile+"`" -Force;Remove-Item `""+$ShortcutDesktop+"`" -Force;Remove-Item -Path `""+$AppFolder+"`" -Recurse -Force;if(!(Test-Path `""+$AppFile+"`" -PathType Leaf) -and !(Test-Path `""+$VersionFile+"`" -PathType Leaf) -and !(Test-Path `""+$MenuFolder+"`" -PathType Container) -and !(Test-Path `""+$ShortcutDesktop+"`" -PathType Leaf) ){[System.Windows.Forms.MessageBox]::Show('Uninstall Success','Dwebplorer');}else{[System.Windows.Forms.MessageBox]::Show('Uninstall Failed','Dwebplorer');}"
        $RegPath = "HKCU:\Software\Dwebplorer"
        if (-not (Test-Path $RegPath)) {
            New-Item -Path $RegPath -Force | Out-Null
        }
        New-ItemProperty -Path $RegPath -Name "Uninstall" -Value $Uninstall -PropertyType String -Force | Out-Null 

    }
}

# Check if installation exist
if((Test-Path $AppFile -PathType Leaf) -and (Test-Path $VersionFile -PathType Leaf))
{
    $version = Get-Content -Path $VersionFile
    if($version -ne $VersionData)
    {
        # Check if running new version or not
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
### (20261207) Browser Window
#########################################################################################
$BrowserWindow = {

    Param($hash)
    
    $ShellFileName = $hash.ShellFileName
    $ScriptFileData = $hash.ScriptFileData
    $ArgumentData = $hash.ArgumentData
    $ParamData = $hash.ParamData

    if($hash.Log)
    {
      $ErrorActionPreference="SilentlyContinue"
      Stop-Transcript | out-null
      $ErrorActionPreference="Continue"
      Start-Transcript -path "$($env:LOCALAPPDATA)\narojilstudio\Dwebplorer\log\ps-log.txt" -append
    }

    function Wait-ServerLaunch
    {
        if($hash.Port -eq $null){
            start-sleep -Milliseconds 10
            Wait-ServerLaunch
        }

    }

    Wait-ServerLaunch

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.Net.Http

    # Load WebView2 DLL
    function Get-WebView2Assemblies {

        $LibFolder = "$($env:LOCALAPPDATA)\narojilstudio\Dwebplorer\WebView2"

        if (Test-Path "$LibFolder\Microsoft.Web.WebView2.WinForms.dll") {
            return $LibFolder
        }

        New-Item -ItemType Directory -Path $LibFolder -Force | Out-Null

        $NuGetPackage = Join-Path $env:TEMP "Microsoft.Web.WebView2.nupkg.zip"

        Write-Host "Downloading WebView2 SDK..."

        $ProgressWindow = {
                Param($hash2)
                
                Add-Type -AssemblyName System.Windows.Forms
                Add-Type -AssemblyName System.Drawing
                [System.Windows.Forms.Application]::EnableVisualStyles()

                $form = New-Object System.Windows.Forms.Form
                $form.Text = 'Setup Dwebplorer';
                $form.Size = New-Object System.Drawing.Size(350, 110)
                $form.StartPosition = "CenterScreen"
                $form.TopMost = $true
                $form.Icon = $hash2.Icon
                $form.FormBorderStyle = "None"

                $label = New-Object System.Windows.Forms.Label
                $label.Location = New-Object System.Drawing.Point(20, 20)
                $label.Size = New-Object System.Drawing.Size(310, 20)
                $label.Text = "Please wait, setup WebView2 SDK..."
                $form.Controls.Add($label)

                $progressBar = New-Object System.Windows.Forms.ProgressBar
                $progressBar.Location = New-Object System.Drawing.Point(20, 50)
                $progressBar.Size = New-Object System.Drawing.Size(310, 20)
                $progressBar.Style = "Marquee"
                $progressBar.MarqueeAnimationSpeed = 30
                $form.Controls.Add($progressBar)

                $form.Add_Shown({
                    $form.Activate()
                })
                
                $hash2.Form = $form
                [void]$form.ShowDialog()              
        }

        $hash2 = [HashTable]::Synchronized(@{})
        $hash2.Form = $null  
        $hash2.Icon = $hash.Icon  
        $RunspacePool = [RunspaceFactory]::CreateRunspacePool()
        $RunspacePool.ApartmentState = "STA"
        $RunspacePool.Open()
        $Job = [powershell]::Create().AddScript($ProgressWindow).AddArgument($hash2)
        $Job.RunspacePool = $RunspacePool
        $null = $Job.BeginInvoke()  
        
        # Disable progress bars to speed up download
        $ProgressPreference = 'SilentlyContinue'

        Invoke-WebRequest `
            -Uri "https://www.nuget.org/api/v2/package/Microsoft.Web.WebView2/1.0.4402.50" `
            -OutFile $NuGetPackage

        Expand-Archive `
            -Path $NuGetPackage `
            -DestinationPath "$env:TEMP\WebView2SDK" `
            -Force

        $Source = Get-ChildItem `
            "$env:TEMP\WebView2SDK\lib" `
            -Recurse `
            -Filter "Microsoft.Web.WebView2*.dll"

        foreach ($dll in $Source) {
            Copy-Item $dll.FullName $LibFolder -Force
        }

        $architecture = (Get-CimInstance Win32_OperatingSystem).OSArchitecture
        $arch = switch ($architecture) {
            "64-bit"  { "x64" }
            "32-bit"  { "x86" }
            "ARM 64-bit Processor" { "arm64" }
            Default { "unknown" }
        }

        $Source = Get-ChildItem `
            "$env:TEMP\WebView2SDK\runtimes\win-$arch\native" `
            -Recurse `
            -Filter "WebView2Loader.dll"

        foreach ($dll in $Source) {
            Copy-Item $dll.FullName $LibFolder -Force
        }
        
        $hash2.Form.Close()
        $Job.Dispose()
        $RunspacePool.Close()
        $RunspacePool.Dispose()

        return $LibFolder
    }

    $WebView2Folder = Get-WebView2Assemblies

    Add-Type -Path "$WebView2Folder\Microsoft.Web.WebView2.Core.dll"
    Add-Type -Path "$WebView2Folder\Microsoft.Web.WebView2.WinForms.dll"

    # Check installed WebView2 Runtime
    function Install-WebView2Runtime {

        $runtimeInstalled = $false

        $runtime1 = (Get-ItemProperty 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' -ErrorAction SilentlyContinue).pv
        $runtime2 = (Get-ItemProperty 'Registry::HKEY_CURRENT_USER\Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' -ErrorAction SilentlyContinue).pv
        $runtime3 = (Get-ItemProperty 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' -ErrorAction SilentlyContinue).pv

        if($runtime1 -and $runtime1 -ne "" -and $runtime1 -ne "0.0.0.0"){
            $runtimeInstalled = $true
        }

        if($runtime2 -and $runtime2 -ne "" -and $runtime2 -ne "0.0.0.0"){
            $runtimeInstalled = $true
        }

        if($runtime3 -and $runtime3 -ne "" -and $runtime3 -ne "0.0.0.0"){
            $runtimeInstalled = $true
        }

        if (-not $runtimeInstalled) {
        
            # Download WebView2 Runtime
        
            $ProgressWindow = {
                    Param($hash2)
                    
                    Add-Type -AssemblyName System.Windows.Forms
                    Add-Type -AssemblyName System.Drawing
                    [System.Windows.Forms.Application]::EnableVisualStyles()

                    $form = New-Object System.Windows.Forms.Form
                    $form.Text = 'Setup Dwebplorer';
                    $form.Size = New-Object System.Drawing.Size(350, 110)
                    $form.StartPosition = "CenterScreen"
                    $form.TopMost = $true
                    $form.Icon = $hash2.Icon
                    $form.FormBorderStyle = "None"

                    $label = New-Object System.Windows.Forms.Label
                    $label.Location = New-Object System.Drawing.Point(20, 20)
                    $label.Size = New-Object System.Drawing.Size(310, 20)
                    $label.Text = "Please wait, setup WebView2 Runtime..."
                    $form.Controls.Add($label)

                    $progressBar = New-Object System.Windows.Forms.ProgressBar
                    $progressBar.Location = New-Object System.Drawing.Point(20, 50)
                    $progressBar.Size = New-Object System.Drawing.Size(310, 20)
                    $progressBar.Style = "Marquee"
                    $progressBar.MarqueeAnimationSpeed = 30
                    $form.Controls.Add($progressBar)

                    $form.Add_Shown({
                        $form.Activate()
                    })

                    $hash2.Form = $form
                    [void]$form.ShowDialog()              
            }

            $hash2 = [HashTable]::Synchronized(@{})
            $hash2.Form = $null  
            $hash2.Icon = $hash.Icon  
            $RunspacePool = [RunspaceFactory]::CreateRunspacePool()
            $RunspacePool.ApartmentState = "STA"
            $RunspacePool.Open()
            $Job = [powershell]::Create().AddScript($ProgressWindow).AddArgument($hash2)
            $Job.RunspacePool = $RunspacePool
            $null = $Job.BeginInvoke()  
            
            # Disable progress bars to speed up download
            $ProgressPreference = 'SilentlyContinue'
        
            $installer = "$env:TEMP\WebView2Setup.exe"

            Invoke-WebRequest `
                -Uri "https://go.microsoft.com/fwlink/p/?LinkId=2124703" `
                -OutFile $installer

            Start-Process $installer "/silent /install" -Wait

            Remove-Item $installer -Force
            
            $hash2.Form.Close()
            $Job.Dispose()
            $RunspacePool.Close()
            $RunspacePool.Dispose()
            
        }
        
    }

    Install-WebView2Runtime
    
    $RuntimeVer = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::GetAvailableBrowserVersionString()
    $RuntimeVer = ($RuntimeVer.Split("."))[2]
    $SdkVer = (Get-Item "$WebView2Folder\Microsoft.Web.WebView2.Core.dll").VersionInfo.ProductVersion
    $SdkVer = ($SdkVer.Split("."))[2]
    if([int]$RuntimeVer -lt [int]$SdkVer)
    {
      [System.Windows.Forms.MessageBox]::Show("Please update the Microsoft Edge WebView2 Runtime to the latest version!","Error");
    }
    
    # Download IPFS Kubo
    function Get-IpfsKuboFolder {

        $LibFolder = "$($env:LOCALAPPDATA)\narojilstudio\Dwebplorer\IpfsKubo"

        if (Test-Path "$LibFolder\kubo\ipfs.exe") {
            return $LibFolder
        }

        New-Item -ItemType Directory -Path $LibFolder -Force | Out-Null

        $KuboPackage = Join-Path $env:TEMP "ipfskubo.zip"

        Write-Host "Downloading IpfsKubo Binary..."
        
        $ProgressWindow = {
                Param($hash2)
                
                Add-Type -AssemblyName System.Windows.Forms
                Add-Type -AssemblyName System.Drawing
                [System.Windows.Forms.Application]::EnableVisualStyles()

                $form = New-Object System.Windows.Forms.Form
                $form.Text = 'Setup Dwebplorer';
                $form.Size = New-Object System.Drawing.Size(350, 110)
                $form.StartPosition = "CenterScreen"
                $form.TopMost = $true
                $form.Icon = $hash2.Icon
                $form.FormBorderStyle = "None"

                $label = New-Object System.Windows.Forms.Label
                $label.Location = New-Object System.Drawing.Point(20, 20)
                $label.Size = New-Object System.Drawing.Size(310, 20)
                $label.Text = "Please wait, setup IPFS Kubo..."
                $form.Controls.Add($label)

                $progressBar = New-Object System.Windows.Forms.ProgressBar
                $progressBar.Location = New-Object System.Drawing.Point(20, 50)
                $progressBar.Size = New-Object System.Drawing.Size(310, 20)
                $progressBar.Style = "Marquee"
                $progressBar.MarqueeAnimationSpeed = 30
                $form.Controls.Add($progressBar)

                $form.Add_Shown({
                    $form.Activate()
                })   

                $hash2.Form = $form
                [void]$form.ShowDialog()              
        }

        $hash2 = [HashTable]::Synchronized(@{})
        $hash2.Form = $null  
        $hash2.Icon = $hash.Icon  
        $RunspacePool = [RunspaceFactory]::CreateRunspacePool()
        $RunspacePool.ApartmentState = "STA"
        $RunspacePool.Open()
        $Job = [powershell]::Create().AddScript($ProgressWindow).AddArgument($hash2)
        $Job.RunspacePool = $RunspacePool
        $null = $Job.BeginInvoke() 

        Invoke-WebRequest `
            -Uri "https://github.com/ipfs/kubo/releases/download/v0.43.2/kubo_v0.43.2_windows-amd64.zip" `
            -OutFile $KuboPackage

        Expand-Archive `
            -Path $KuboPackage `
            -DestinationPath $LibFolder `
            -Force
            
        $hash2.Form.Close()
        $Job.Dispose()
        $RunspacePool.Close()
        $RunspacePool.Dispose()

        return $LibFolder
    }

    $IpfsKuboFolder = Get-IpfsKuboFolder
    $hash.IpfsKuboFolder = $IpfsKuboFolder

    Write-Host $IpfsKuboFolder
    
    #Kubo launcher in the background
    $StartIpfsKubo = {
            Param($hash)

        # Define base dir
        $BaseDir = $hash.IpfsKuboFolder
        $IpfsExe = Join-Path $BaseDir "kubo\ipfs.exe"
        $env:IPFS_PATH = Join-Path $BaseDir "ipfs_repo"

        # Initialize the repository if it does not exist
        if (-not (Test-Path $env:IPFS_PATH)) {
            & $IpfsExe init --profile=server
            
            & $IpfsExe config Addresses.API "/ip4/127.0.0.1/tcp/0"
            & $IpfsExe config Addresses.Gateway "/ip4/127.0.0.1/tcp/0"
        }

        # Start the Kubo daemon in the background
        $DaemonProcess = Start-Process -FilePath $IpfsExe `
            -ArgumentList "daemon" `
            -PassThru `
            -WindowStyle Hidden

        # Wait until the gateway is ready 
        do {
            Start-Sleep -Milliseconds 500
            $Ready = try {
                $gateway = Get-Content -Path "$env:IPFS_PATH\gateway" -ErrorAction Stop
                $res = Invoke-WebRequest $gateway -ErrorAction Stop
                Write-Host "Content = "+$res.Content
                $true
            } catch { 
              Write-Host $_.Exception.Message
              #[System.Windows.Forms.MessageBox]::Show($_.Exception.Message);
              if($_.Exception.Message -like "*404*")
              {
                $true
              }
              else
              {
                $false
              } 
            }
        } until ($Ready)

        Write-Host "Kubo Daemon running (PID: $($DaemonProcess.Id))"

        $gateway = Get-Content -Path "$env:IPFS_PATH\gateway"
        
        $hash.KuboGateway = $gateway
        $hash.KuboDaemonID = $DaemonProcess.Id
        # Kubo initilaized finish    
    }
    
    $pskubo = [powershell]::Create().AddScript($StartIpfsKubo).AddArgument($hash)
    $handlekubo = $pskubo.BeginInvoke()
    
    Add-Type -AssemblyName System.Web
    
    # Create the main Form and TabControl
    [Windows.Forms.Application]::EnableVisualStyles()
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Dwebplorer"
    $form.Width = 1200
    $form.Height = 800
    $form.Icon = $hash.Icon
    $form.StartPosition = "CenterScreen"
    $form.TopMost = $false
    
    $tabControl = New-Object System.Windows.Forms.TabControl
    $tabControl.Dock = [System.Windows.Forms.DockStyle]::Fill
	$tabControl.ShowToolTips = $true
    $form.Controls.Add($tabControl) 
    
    #Check Message
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 25
    
    $timer.Add_Tick({
        if($hash.Message)
        {
            $url = $hash.Message
            $hash.Message = $null
            $uri = [System.Uri]$url
            $params = [System.Web.HttpUtility]::ParseQueryString($uri.Query)
            if($params["url"] -ne "" -and !($params["url"].StartsWith("-")))
            {
                & $AddNewTab -Url $params["url"]
            }
        }
        if($handlekubo.IsCompleted)
        {
            $result = $pskubo.EndInvoke($handlekubo)
            $pskubo.Dispose()
        }
    })    
    
    $timer.Start()
    $form.Add_FormClosed({ $timer.Dispose() })             
    
    # Track tab numbering
    $script:TabCounter = 0 
    
    $HomePage = "dwebplorer://welcome/"
    
    $AddNewTab = {
        param([string]$Url)
        $script:TabCounter++ 
        
        $userDataFolder = Join-Path "$($env:LOCALAPPDATA)\narojilstudio\Dwebplorer" "DwebplorerData" 
        
        $schemeList = New-Object 'System.Collections.Generic.List[Microsoft.Web.WebView2.Core.CoreWebView2CustomSchemeRegistration]'
        
        $IpfsScheme = New-Object Microsoft.Web.WebView2.Core.CoreWebView2CustomSchemeRegistration("ipfs")
        $IpfsScheme.TreatAsSecure = $true
        $IpfsScheme.HasAuthorityComponent = $true   
        $IpfsScheme.AllowedOrigins.Add("*")
        $schemeList.Add($IpfsScheme) 

        $IpnsScheme = New-Object Microsoft.Web.WebView2.Core.CoreWebView2CustomSchemeRegistration("ipns")
        $IpnsScheme.TreatAsSecure = $true
        $IpnsScheme.HasAuthorityComponent = $true   
        $IpnsScheme.AllowedOrigins.Add("*")
        $schemeList.Add($IpnsScheme) 
        
        $dwebplorerScheme = New-Object Microsoft.Web.WebView2.Core.CoreWebView2CustomSchemeRegistration("dwebplorer")
        $dwebplorerScheme.TreatAsSecure = $true
        $dwebplorerScheme.HasAuthorityComponent = $true   
        $dwebplorerScheme.AllowedOrigins.Add("*")
        $schemeList.Add($dwebplorerScheme)    

        # Route all traffic to proxy
        #$WebView2Options = [Microsoft.Web.WebView2.Core.CoreWebView2EnvironmentOptions]::new("--proxy-server=http://127.0.0.1:"+$hash.Port+" --proxy-bypass-list=<-loopback>", $null, $null, $false, $schemeList)
        
        # Block DNS and IP request except local, caveat : localhost not proxied
        #$WebView2Options = [Microsoft.Web.WebView2.Core.CoreWebView2EnvironmentOptions]::new("--disable-features=AsyncDns --host-resolver-rules=`"MAP * 0.0.0.0, EXCLUDE 127.0.0.1, EXCLUDE localhost`"", $null, $null, $false, $schemeList)
        
        # Block DNS only , caveat : chromium not include localhost in pac
        $WebView2Options = [Microsoft.Web.WebView2.Core.CoreWebView2EnvironmentOptions]::new("--proxy-pac-url=`"http://127.0.0.1:"+$hash.Port+"/pac`" --proxy-bypass-list=`"<-loopback>`"", $null, $null, $false, $schemeList)  
        
        $WebView2Options.AreBrowserExtensionsEnabled = $true             
               
        $envObj = `
        [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync(
            $null,
            $userDataFolder,
            $WebView2Options
        ).Result
        
        # Create a new TabPage
        $tabPage = New-Object System.Windows.Forms.TabPage
        $tabPage.Text = "Loading..."
        $tabControl.TabPages.Add($tabPage)
        $tabControl.SelectedTab = $tabPage 
        
        # Toolbar
        $toolbar = New-Object System.Windows.Forms.Panel
        $toolbar.Dock = "Top"
        $toolbar.Height = 40

        # Back
        $btnBack = New-Object System.Windows.Forms.Button
        $btnBack.Text = "<"
        $btnBack.Width = 40
        $btnBack.Location = New-Object Drawing.Point(5,5)
        $btnBackInfo = New-Object System.Windows.Forms.ToolTip
        $btnBackInfo.SetToolTip($btnBack, "Back")

        # Forward
        $btnForward = New-Object System.Windows.Forms.Button
        $btnForward.Text = ">"
        $btnForward.Width = 40
        $btnForward.Location = New-Object Drawing.Point(50,5)
        $btnForwardInfo = New-Object System.Windows.Forms.ToolTip
        $btnForwardInfo.SetToolTip($btnForward, "Forward")

        # Refresh
        $btnRefresh = New-Object System.Windows.Forms.Button
        $btnRefresh.Text = "<>"
        $btnRefresh.Width = 40
        $btnRefresh.Location = New-Object Drawing.Point(95,5)
        $btnRefreshInfo = New-Object System.Windows.Forms.ToolTip
        $btnRefreshInfo.SetToolTip($btnRefresh, "Refresh")

        # Home
        $btnHome = New-Object System.Windows.Forms.Button
        $btnHome.Text = "Home"
        $btnHome.Width = 60
        $btnHome.Location = New-Object Drawing.Point(140,5)
        $btnHomeInfo = New-Object System.Windows.Forms.ToolTip
        $btnHomeInfo.SetToolTip($btnHome, "Home")

        # Address Bar
        $txtUrl = New-Object System.Windows.Forms.TextBox
        $txtUrl.Name = "txtUrl"
        $txtUrl.Anchor = [System.Windows.Forms.AnchorStyles]"Top, Left, Right"
        $txtUrl.Location = New-Object Drawing.Point(205,5)
        $txtUrl.Width = 850            
        
        # Panel Right
        $panelR = New-Object System.Windows.Forms.Panel
        $panelR.Location = New-Object System.Drawing.Point(328, 328)
        $panelR.Size = New-Object System.Drawing.Size(225, 72)
        $panelR.Dock = [System.Windows.Forms.DockStyle]::Right
        
        # Panel Left
        $panelL = New-Object System.Windows.Forms.Panel
        $panelL.Location = New-Object System.Drawing.Point(328, 328)
        $panelL.Size = New-Object System.Drawing.Size(104, 72)
        $panelL.Dock = [System.Windows.Forms.DockStyle]::Fill        

        # Go
        $btnGo = New-Object System.Windows.Forms.Button
        $btnGo.Text = "Go"
        $btnGo.Width = 50
        $btnGo.Location = New-Object Drawing.Point(5,5)
        $btnGoInfo = New-Object System.Windows.Forms.ToolTip
        $btnGoInfo.SetToolTip($btnGo, "Go")
        
        # New Tab
        $btnNew = New-Object System.Windows.Forms.Button
        $btnNew.Text = "+"
        $btnNew.Width = 50
        $btnNew.Location = New-Object Drawing.Point(60,5) 
        $btnNewInfo = New-Object System.Windows.Forms.ToolTip
        $btnNewInfo.SetToolTip($btnNew, "New tab")
        
        # Close Tab
        $btnClose = New-Object System.Windows.Forms.Button
        $btnClose.Text = "x"
        $btnClose.Width = 50
        $btnClose.Location = New-Object Drawing.Point(115,5)
        $btnCloseInfo = New-Object System.Windows.Forms.ToolTip
        $btnCloseInfo.SetToolTip($btnClose, "Close tab")        

        # Setting Tab
        $btnSetting = New-Object System.Windows.Forms.Button
        $btnSetting.Text = "..."
        $btnSetting.Width = 50
        $btnSetting.Location = New-Object Drawing.Point(170,5) 
        $btnSettingInfo = New-Object System.Windows.Forms.ToolTip
        $btnSettingInfo.SetToolTip($btnSetting, "Menu")
        
        $panelR.Controls.Add($btnGo)
        $panelR.Controls.Add($btnNew)
        $panelR.Controls.Add($btnClose)
        $panelR.Controls.Add($btnSetting)

        $panelL.Controls.AddRange(@(
            $btnBack,
            $btnForward,
            $btnRefresh,
            $btnHome,
            $txtUrl    
        ))
        
        $toolbar.Controls.Add($panelL)
        $toolbar.Controls.Add($panelR)

        # Status Bar
        $statusBar = New-Object System.Windows.Forms.StatusStrip
        $statusBar.Name = "statusBar"

        $statusLabel = New-Object System.Windows.Forms.ToolStripStatusLabel
        $statusLabel.Name = "statusLabel"
        $statusLabel.Spring = $true
        $statusLabel.Text = "Ready"
        $statusLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
        
        $progressBar = New-Object System.Windows.Forms.ToolStripProgressBar
        $progressBar.Name = "progressBar"
        $progressBar.Minimum = 0
        $progressBar.Maximum = 100
        $progressBar.Value = 0
        $progressBar.Width = 150
        $progressBar.Style = "Marquee"
        $progressBar.MarqueeAnimationSpeed = 30
        $progressBar.Visible = $false

        $statusBar.Items.Add($statusLabel)
        $statusBar.Items.Add($progressBar)

        # WebView2
        $webview = New-Object Microsoft.Web.WebView2.WinForms.WebView2
        $webview.Dock = "Fill"

        $tabPage.Controls.Add($webview)
        $tabPage.Controls.Add($toolbar)
        $tabPage.Controls.Add($statusBar)
        
        # Helper function to sanitise url before navigation
        $Navigate = {
            param($Url)

            if ([string]::IsNullOrWhiteSpace($Url)) {
                return
            }

            try {
                $currentUri = [System.Uri]$Url
                $targeturl = $null
                if($currentUri.Scheme -eq $null)
                {
                  $targeturl = "http://"+$Url
                }else{
                  $targeturl = $Url
                }
                if ($webview.CoreWebView2) {
                    
                    $txtUrl.Text = $targeturl
                    #$webview.CoreWebView2.Navigate($targeturl)
                    $webview.Source = [System.Uri]$targeturl
                }
            }
            catch {
                [System.Windows.Forms.MessageBox]::Show("Invalid URL format", "Error")
            }
        }.GetNewClosure()
        
   
        
        # Event Go
        $btnGo.Add_Click({
            & $Navigate $txtUrl.Text
        }.GetNewClosure())
        
        # Event New
        $btnNew.Add_Click({
            & $AddNewTab -Url $HomePage
        }.GetNewClosure())    
        
        # Event Close
        $btnClose.Add_Click({
            if ($null -ne $tabControl.SelectedTab) {
                $tabControl.TabPages.Remove($tabControl.SelectedTab)
                if ($null -eq $tabControl.SelectedTab) {
                    & $AddNewTab -Url $HomePage
                }else{
					$lastTab = $tabControl.TabPages[-1]
					$tabControl.SelectedTab = $lastTab
				}
            }            
        }.GetNewClosure()) 
        
        $settingMenu = New-Object System.Windows.Forms.ContextMenuStrip 
        
        $CreateMenu = {
            $listTask = $webview.CoreWebView2.Profile.GetBrowserExtensionsAsync()         
            $timer = New-Object System.Windows.Forms.Timer
            $timer.Interval = 25

            $timer.Tag = @{
                listTask = $listTask
                settingMenu = $settingMenu
                userDataFolder = $userDataFolder
                envObj = $envObj
                hash = $hash
                Navigate = $Navigate
                webview = $webview
            }

            $timer.add_Tick({
                param($t, $tickArgs)
                $ctx = $t.Tag
                if (-not $ctx.listTask.IsCompleted) { return }
                $t.Stop()
                try {
                    $settingMenu.Items.Clear()
                    $extensions = $ctx.listTask.GetAwaiter().GetResult()
                    
                    foreach ($ext in $extensions)
                    {
                        if($ext.IsEnabled -and ($ext.Name -ne "Microsoft Clipboard Extension") -and ($ext.Name -ne "Microsoft Edge PDF Viewer"))
                        {
                          $itemMenuSettings = $settingMenu.Items.Add($ext.Name)
                          
                          function Get-ExtensionManifestInfo {
                              param($extId, $baseUserDataDir)

                              $prefsPath = Join-Path $baseUserDataDir "EBWebView\Default\Secure Preferences"
                              if (-not (Test-Path $prefsPath)) { return $null }

                              try {
                                  $prefs = Get-Content -Path $prefsPath -Raw -Encoding UTF8 | ConvertFrom-Json
                                  $extSetting = $prefs.extensions.settings.PSObject.Properties[$extId].Value
                                  
                                  if (-not $extSetting -or -not $extSetting.path) { return $null }

                                  $extFolder = $extSetting.path
                                  $manifestPath = Join-Path $extFolder "manifest.json"
                                  if (-not (Test-Path $manifestPath)) { return $null }

                                  $manifest = Get-Content -Path $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
                                  
                                  $popupRel = $null
                                  if ($manifest.action.default_popup) { $popupRel = $manifest.action.default_popup }
                                  elseif ($manifest.browser_action.default_popup) { $popupRel = $manifest.browser_action.default_popup }

                                  $iconObj = $null
                                  if ($manifest.action.default_icon) { $iconObj = $manifest.action.default_icon }
                                  elseif ($manifest.browser_action.default_icon) { $iconObj = $manifest.browser_action.default_icon }
                                  elseif ($manifest.icons) { $iconObj = $manifest.icons }

                                  $iconRel = $null
                                  if ($iconObj -is [string]) {
                                      $iconRel = $iconObj
                                  } elseif ($iconObj) {
                                      foreach ($size in @("32", "48", "24", "16", "128")) {
                                          if ($iconObj.PSObject.Properties[$size]) {
                                              $iconRel = $iconObj.$size
                                              break
                                          }
                                      }
                                      if (-not $iconRel) {
                                          $firstProp = $iconObj.PSObject.Properties | Select-Object -First 1
                                          if ($firstProp) { $iconRel = $firstProp.Value }
                                      }
                                  }

                                  $iconFullPath = $null
                                  if ($iconRel) {
                                      $candidate = Join-Path $extFolder ($iconRel.TrimStart('/') -replace '/', '\')
                                      if (Test-Path $candidate) { $iconFullPath = $candidate }
                                  }

                                  return [PSCustomObject]@{
                                      IconPath  = $iconFullPath
                                      PopupPath = $popupRel
                                  }
                              } catch {
                                  [System.Windows.Forms.MessageBox]::Show("Error: $($_.Exception.Message)")
                                  return $null
                              }
                          }
                          
                          function Load-ImageUnlocked {
                              param($filePath)
                              if (-not $filePath -or -not (Test-Path $filePath)) { return $null }
                              try {
                                  $bytes = [System.IO.File]::ReadAllBytes($filePath)
                                  $ms = New-Object System.IO.MemoryStream(,$bytes)
                                  return [System.Drawing.Image]::FromStream($ms)
                              } catch {
                                  return $null
                              }
                          }
                          
                          $meta = Get-ExtensionManifestInfo -extId $ext.Id -baseUserDataDir $ctx.userDataFolder
                          
                          $img  = if ($meta) { Load-ImageUnlocked -filePath $meta.IconPath } else { $null }
                          $popup = if ($meta) { $meta.PopupPath } else { $null }
                          
                          $itemMenuSettings.Name = $ext.Id
                          $itemMenuSettings.Tag = $popup
                          $itemMenuSettings.Image = $img
                          
                          $itemMenuSettings.Add_Click({
                              param($btnSender, $e)
                              if($btnSender.Tag)
                              {
                                
                                try{
                                  function Show-ExtensionPopup {
                                      param($extId, $extName, $popupPath)

                                      if (-not $popupPath) {
                                          [System.Windows.Forms.MessageBox]::Show("No popup.", "Error")
                                          return
                                      }

                                      $popupForm = New-Object System.Windows.Forms.Form
                                      $popupForm.Text = $extName
                                      $popupForm.Size = New-Object System.Drawing.Size(380, 500)
                                      $popupForm.MinimizeBox = $false
                                      $popupForm.MaximizeBox = $false
                                      $popupForm.ShowInTaskbar = $false
                                      $popupForm.StartPosition = "Manual"
                                      $popupForm.FormBorderStyle = "None"
                                      
                                      $point = $ctx.hash.Form.PointToScreen([System.Drawing.Point]::Empty)
                                      $popupForm.Location = New-Object System.Drawing.Point(($ctx.hash.Form.Width - 400 + $ctx.hash.Form.Left), ($point.Y + 80))

                                      $popupWebView = New-Object Microsoft.Web.WebView2.WinForms.WebView2
                                      $popupWebView.Dock = [System.Windows.Forms.DockStyle]::Fill
                                      $popupForm.Controls.Add($popupWebView)
                                      
                                      $ctx = $ctx
                                      
                                      $popupWebView.add_CoreWebView2InitializationCompleted({
                                          param($sender, $e)
                                          
                                          if ($e.IsSuccess) {
                                              $mainUrl = $ctx.webview.CoreWebView2.Source -replace '"', '\"'
                                              $mainTitle = $ctx.webview.CoreWebView2.DocumentTitle -replace '"', '\"'
                                              $polyfillScript = '
                                                if (typeof chrome !== "undefined") {
                                                    chrome.tabs = chrome.tabs || {};
                                                    chrome.tabs.query = function(queryInfo, callback) {
                                                        const fakeTab = [{
                                                            id: 1,
                                                            index: 0,
                                                            windowId: 1,
                                                            active: true,
                                                            highlighted: true,
                                                            url: "'+$mainUrl+'",
                                                            title: "'+$mainTitle+'",
                                                            status: "complete"
                                                        }];
                                                        if (typeof callback === "function") {
                                                            callback(fakeTab);
                                                        }
                                                        return Promise.resolve(fakeTab);
                                                    };
                                                }
                                              '
                                              $scriptTask = $popupWebView.CoreWebView2.AddScriptToExecuteOnDocumentCreatedAsync($polyfillScript)
                                              
                                              $scriptId = Wait-Task $scriptTask
                                                                                            
                                              Start-Sleep -Milliseconds 100
                                              
                                              $cleanPath = $popupPath.TrimStart('/')
                                              
                                              $popupWebView.Source = [Uri]"chrome-extension://$extId/$cleanPath"
                                              
                                          }
                                      }.GetNewClosure())

                                      $popupForm.add_Load({
                                          $popupWebView.EnsureCoreWebView2Async($ctx.envObj) | Out-Null
                                      })
                                      
                                      $popupForm.add_Deactivate({
                                          $popupForm.Close()
                                      }.GetNewClosure())

                                      [void]$popupForm.Show($ctx.hash.Form)
                                  }
                                  
                                  Show-ExtensionPopup -extId $btnSender.Name -extName $btnSender.Name -popupPath $btnSender.Tag
                                }catch{
                                  [System.Windows.Forms.MessageBox]::Show("Error: $($_.Exception.Message)")
                                }
                              }
                              else
                              {
                                [System.Windows.Forms.MessageBox]::Show("No action available")
                              }
                          }.GetNewClosure())
                        }
                    }
                    
                    $itemMenuSettings = $settingMenu.Items.Add("Settings")
                    $itemMenuSettings.Add_Click({
                        & $AddNewTab -Url "dwebplorer://settings/"
                    }) 
                }
                catch 
                { 
                    [System.Windows.Forms.MessageBox]::Show("Error: $($_.Exception.Message)")
                }
                finally {
                    $t.Dispose()
                }
            })
            $timer.Start()                    
        }.GetNewClosure() 
        
        # Event Setting
        $btnSetting.Add_Click({
            #& $CreateMenu
            $point = New-Object System.Drawing.Point(($btnSetting.Width-$settingMenu.Width), $btnSetting.Height)
            $settingMenu.Show($btnSetting, $point)
        }.GetNewClosure())    
        
        # Enter Address Bar
        $txtUrl.Add_KeyDown({
            if ($_.KeyCode -eq "Enter") {
                $_.SuppressKeyPress = $true
                & $Navigate $txtUrl.Text
            }
        }.GetNewClosure())

        # Back
        $btnBack.Add_Click({
            if ($webview.CanGoBack) {
                $webview.GoBack()
            }

        }.GetNewClosure())

        # Forward
        $btnForward.Add_Click({
            if ($webview.CanGoForward) {
                $webview.GoForward()
            }
        }.GetNewClosure())

        # Refresh
        $btnRefresh.Add_Click({
            $webview.Reload()
        }.GetNewClosure())

        # Home
        $btnHome.Add_Click({
            & $Navigate $HomePage
        }.GetNewClosure())                 

        $webview.add_CoreWebView2InitializationCompleted({
            param($sender, $e)
            
            if ($e.IsSuccess) {
            
                # Create menu
                $CreateMenu = $CreateMenu
                & $CreateMenu
                
                # Update the tab title when the page title changes
                $sender.CoreWebView2.add_DocumentTitleChanged({
                    param($coreSender, $eventArgs)
                    $sender.Visible = $true
                    $tabPage = $sender.Parent
                    $fullTitle = $coreSender.DocumentTitle+" | "+$sender.Source.AbsoluteUri
                    $tabPage.ToolTipText = $fullTitle
                    if ($fullTitle.Length -gt 20) {
                      $tabPage.Text = $fullTitle.Substring(0, 17) + "..."
                    } else {
                      $tabPage.Text = $fullTitle
                    }
                    $foundControls = $tabPage.Controls.Find("txtUrl", $true)
                    $txtUrl = $foundControls[0]
                    $txtUrl.Text = $sender.Source.AbsoluteUri
                }.GetNewClosure())

                # Intercept new windows (target="_blank", window.open, or context menu)
                $sender.CoreWebView2.add_NewWindowRequested({
                    param($coreSender, $eventArgs)
                    # Cancel the default popup window
                    $eventArgs.Handled = $true
                    # Open the requested URI in a new TabPage
                    & $AddNewTab -Url $eventArgs.Uri
                })
                
                $sender.CoreWebView2.add_ContextMenuRequested({
                    param($coreSender, $e)

                    $menuItems = $e.MenuItems

                    for ($i = 0; $i -lt $menuItems.Count; $i++) {
                        if ($menuItems[$i].Name -eq "openLinkInNewWindow") {

                            $linkUri = $e.ContextMenuTarget.LinkUri

                            $newTabItem = $coreSender.Environment.CreateContextMenuItem(
                                "Open link in new &tab",
                                $null, # System.IO.Stream for a custom icon
                                [Microsoft.Web.WebView2.Core.CoreWebView2ContextMenuItemKind]::Command
                            )

                            $newTabItem.add_CustomItemSelected({
                                & $AddNewTab -Url $linkUri
                            }.GetNewClosure())

                            $menuItems.RemoveAt($i)
                            $menuItems.Insert($i, $newTabItem)
                            break
                        }
                    }
                })
                
                
                # Event navigation starting
                $sender.CoreWebView2.add_NavigationStarting({
                    param($coreSender,$eventArgs)
                    $sender.Visible = $true
                    $tabPage = $sender.Parent
                    $foundControls = $tabPage.Controls.Find("statusBar", $true)
                    $statusBar = $foundControls[0]
                    $foundControls = $statusBar.Items.Find("statusLabel", $true)                    
                    $statusLabel = $foundControls[0]
                    $statusLabel.Text = "Loading..."
                    $foundControls = $statusBar.Items.Find("progressBar", $true)                    
                    $progressBar = $foundControls[0]
                    $progressBar.Visible = $true
                    
                    #intercept custom scheme uri
                    if($eventArgs)
                    {
                        $uri = $eventArgs.Uri
                        if ($uri.StartsWith("gossipsub://"))
                        {
                            $eventArgs.Cancel = $true
                            $httpUrl = $uri -replace '^gossipsub://','http://gossipsub//'
                            $uriBuilder = [System.UriBuilder]$uri
                            $uriBuilder.Host = $uriBuilder.Host+".gossipsub.localhost"
                            $uriBuilder.Scheme = "http"
                            $updatedUrl = $uriBuilder.Uri.AbsoluteUri
                            $coreSender.Navigate($updatedUrl)
                        }      
                    }
                    else
                    {
                        Write-Host "NULL"
                    }                     
                }.GetNewClosure())
                
                # Event navigation completed
                $sender.CoreWebView2.add_NavigationCompleted({
                    $sender.Visible = $true
                    $tabPage = $sender.Parent
                    $foundControls = $tabPage.Controls.Find("statusBar", $true)
                    $statusBar = $foundControls[0]
                    $foundControls = $statusBar.Items.Find("statusLabel", $true)                    
                    $statusLabel = $foundControls[0]
                    $statusLabel.Text = "Done" 
                    $foundControls = $statusBar.Items.Find("progressBar", $true)                    
                    $progressBar = $foundControls[0]
                    $progressBar.Visible = $false
                    
                    $foundControls = $tabPage.Controls.Find("txtUrl", $true)
                    $txtUrl = $foundControls[0]
                    
                    # Event done for custom scheme
                    $uri = $sender.Source.AbsoluteUri
                    $currentUri = [System.Uri]$uri
                    if ($currentUri.Scheme -eq "ipfs" -or $currentUri.Scheme -eq "ipns" -or $currentUri.Scheme -eq "dwebplorer") 
                    {
                          $txtUrl.Text = $uri
                    }
                    else
                    {
                        try {
                            $uriBuilder = [System.UriBuilder]$uri
                            $domain = $uriBuilder.Host
                            $targetMark = [System.IO.Path]::GetExtension($domain)   
                            $targetName = $null
                            $targetExt = $null
                            if($targetMark -eq ".localhost"){
                                $truedomain = [System.IO.Path]::GetFileNameWithoutExtension($domain)
                                $targetName = [System.IO.Path]::GetFileNameWithoutExtension($truedomain)
                                $targetExt = [System.IO.Path]::GetExtension($truedomain)
                                $targetExt = $targetExt -replace '^.',''
                            }
                            $uriBuilder.Host = $targetName
                            $uriBuilder.Scheme = $targetExt
                            $uriBuilder.Port = -1
                            $updatedUrl = $uriBuilder.Uri.ToString()                                       
                            
                            if ($targetExt -eq "gossipsub")
                            {
                                $httpUrl = $uri -replace '^http://gossipsub//','gossipsub://'
                                $txtUrl.Text = $updatedUrl
                            }
                            else
                            {
                                $txtUrl.Text = $uri
                            }
                        }
                        catch 
                        {
                            Write-Host "NULL"
                            $txtUrl.Text = $uri
                        }
                    }                                   
                }.GetNewClosure())
                
                # Intercept all scheme
                $sender.CoreWebView2.AddWebResourceRequestedFilter(
                    "*", 
                    [Microsoft.Web.WebView2.Core.CoreWebView2WebResourceContext]::All
                )  
                
                $proxy = [System.Net.WebProxy]::new("http://127.0.0.1:"+$hash.Port)
                $handler = [System.Net.Http.HttpClientHandler]::new()
                $handler.Proxy = $proxy
                $handler.UseProxy = $true
                $client = [System.Net.Http.HttpClient]::new($handler)
                
                $proxyaddress = "http://127.0.0.1:"+$hash.Port 
                
                $version = $hash.Version                                

                # Web Resource Handler
                $sender.CoreWebView2.add_WebResourceRequested({
                
                    param($coreSender, $reqArgs)

                    $sender.Visible = $true
                    $tabPage = $sender.Parent
                    $tabControl = $tabPage.Parent
                    $form = $tabControl.Parent
                    
                    $deferral = $reqArgs.GetDeferral()
                    $currentUri = [System.Uri]$reqArgs.Request.Uri
                    $uriBuilder = [System.UriBuilder]$reqArgs.Request.Uri
                    $deferralcomplete = $true
                    
                    try
                    {   
                      if ($currentUri.Scheme -eq "dwebplorer") 
                      {
                            $domain = $currentUri.Host
                            if($domain -eq "welcome")
                            {
                                  $htmlContent = '
                                  <!DOCTYPE html>
                                  <htmL>
                                  <header>
                                    <title>Welcome</title>
                                    <style>
                                      body {
                                        ont-family: BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
                                        font-size:1em;
                                        background:#333333;
                                        color:#ffffff;
                                      }
                                      
                                      a,a:visited {
                                        text-decoration:none;
                                        color: #0000EE;
                                      }
                                      
                                      table {
                                        border-collapse: collapse;
                                        background:#ffffff;
                                        color:#000000;
                                      }

                                      td, th {
                                        border: 1px solid #ddd;
                                        padding: 5px;
                                      }

                                      tr:nth-child(even){background-color: #f2f2f2;}

                                      tr:hover {background-color: #ddd;}

                                      th {
                                        padding-top: 5px;
                                        padding-bottom: 5px;
                                        text-align: center;
                                        background-color: #282828;
                                        color: white;
                                      }
                                      
                                      .address-bar {
                                        display: flex;
                                        align-items: center;
                                        width: 100%;
                                        max-width: 1000px;
                                        min-width:600px;
                                        height: 40px;
                                        background-color: #ffffff;
                                        border: 1px solid #dfe1e5;
                                        border-radius: 20px;
                                        padding: 0 14px;
                                        box-shadow: 0 1px 3px rgba(0, 0, 0, 0.08);
                                        transition: box-shadow 0.2s, border-color 0.2s;
                                      }

                                      .address-bar:focus-within {
                                        border-color: #1a73e8;
                                        box-shadow: 0 0 0 2px rgba(26, 115, 232, 0.2);
                                      }

                                      .icon {
                                        color: #5f6368;
                                        margin-right: 10px;
                                        display: flex;
                                        align-items: center;
                                      }

                                      .address-input {
                                        flex: 1;
                                        border: none;
                                        outline: none;
                                        background: transparent;
                                        font-size: 14px;
                                        color: #202124;
                                        caret-color: #1a73e8;
                                      }

                                      .address-input::placeholder {
                                        color: #80868b;
                                      }
                                    </style>
                                  </header>
                                  <body>
                                      <div style="display:flex;flex-direction: column;flex-wrap: nowrap;align-content: center;justify-content: center;align-items: center;height:90vh;">
                                          <div class="main" style="border-radius:10px 10px 10px 10px;padding:30px;display: flex;flex-direction: column;flex-wrap: nowrap;justify-content: center;align-items: center;">
                                            <p>
                                              <span style="display:inline-block;width:100%;text-align:center;font-size:1.5rem;font-weight:bold;">Dwebplorer</span></br>
                                              <span style="display:inline-block;width:100%;text-align:center;font-size:1.1rem;font-weight:bold;">A Truly Decentralized P2P Web Browser</span></br></br>
                                            </p>
                                            <div class="address-bar">
                                              
                                              <span class="icon">
                                                <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                                                  <rect x="3" y="11" width="18" height="11" rx="2" ry="2"></rect>
                                                  <path d="M7 11V7a5 5 0 0 1 10 0v4"></path>
                                                </svg>
                                              </span>

                                              
                                              <input 
                                                type="text" 
                                                class="address-input" 
                                                id="address" 
                                                placeholder="ipfs://bafybeiemxf5abjwjbikoz4mc3a3dla6ual3jsgpdr4cjr3oz3evfyavhwq" 
                                                autofocus
                                              />
                                            </div>
                                            <p style="font-size:0.8em;color:#A8C7FA;">
                                              <a style="color:#A8C7FA;" href="javascript:" id="btnprotocols">Supported Website Protocols</a> | <a style="color:#A8C7FA;" href="ipns://npub1jcaprh2xqzvwyle6a8tfsulaxdjrcllw9j2zcv058fa3ml4z056su7rr8u.nostr">Awesome dWeb</a>
                                            </p>
                                            <table id="protocols" style="display:none;">
                                              <tr>
                                                <th colspan="3">IPFS - InterPlanetary File System</th>
                                              </tr>
                                              <tr>
                                                <td>IPFS Format</td>
                                                <td><a href ="ipfs://bafybeiemxf5abjwjbikoz4mc3a3dla6ual3jsgpdr4cjr3oz3evfyavhwq">ipfs://bafybeiemxf5abjwjbikoz4mc3a3dla6ual3jsgpdr4cjr3oz3evfyavhwq</a></td>
                                                <td><a href ="ipfs://bafybeieqikrxw6kjbu2aojxr5ypfzb4gk75pkvrfzef6yiv6jucec427e4/ipfs-uri/">Standard</a></td>
                                              </tr>
                                                <th colspan="3">IPNS - InterPlanetary Name System</th>
                                              <tr>
                                              <tr>
                                                <td>IPNS Format</td>
                                                <td><a href ="ipns://k51qzi5uqu5dlchmlkykehdo632tz4iikxof0gwxfmqaiaodevs7bpd3vyjar5/">ipns://k51qzi5uqu5dlchmlkykehdo632tz4iikxof0gwxfmqaiaodevs7bpd3vyjar5/</a></td>
                                                <td><a href ="ipfs://bafybeieqikrxw6kjbu2aojxr5ypfzb4gk75pkvrfzef6yiv6jucec427e4/ipns-uri/">Standard</a></td>
                                              </tr>
                                              <tr>
                                                <th colspan="3">DNSLink - Domain Name System Link</th>
                                              </tr>
                                              <tr>
                                                <td>DNSLink Format</td>
                                                <td><a href="ipns://ipfs.tech/">ipns://ipfs.tech</a></td>
                                                <td><a href ="ipfs://bafybeiberqn7oisczeniv27afuqlcuk43gcn773p2gyzrpkunj62cm2jgm">Standard</a></td>
                                              </tr>
                                              <tr>
                                                <th colspan="3">ENS - Ethereum Name Service</th>
                                              </tr>
                                              <tr>
                                                <td>ENS Format</td>
                                                <td><a href ="ipns://vitalik.eth">ipns://vitalik.eth</a></td>
                                                <td><a href ="ipns://planetable.eth/B8A3D2D3-40AC-4248-B013-D51FFA608768/">Standard</a></td>
                                              </tr>
                                              <tr>
                                                <th colspan="3">NDS - Nostr Domain System</th>
                                              </tr>
                                              <tr>
                                                <td>NDS Format</td>
                                                <td><a href ="ipns://npub1ezxrxrulf983pxv0s2rg43hmnkq2f8u2jws335u8zhyqfd0x7llqu8c9he.nostr">ipns://npub1ezxrxrulf983pxv0s2rg43hmnkq2f8u2jws335u8zhyqfd0x7llqu8c9he.nostr</a></td>
                                                <td><a href ="ipns://npub1jcaprh2xqzvwyle6a8tfsulaxdjrcllw9j2zcv058fa3ml4z056su7rr8u.nostr/nds.html">Standard</a></td>
                                              </tr>
                                            </table>
                                            <script>
                                              document.getElementById("btnprotocols").addEventListener("click", function(event) {
                                                  let dis = document.getElementById("protocols").style.display
                                                  if(dis === "none")
                                                  {
                                                    document.getElementById("protocols").style.display = "block"
                                                  }
                                                  else
                                                  {
                                                    document.getElementById("protocols").style.display = "none"
                                                  }
                                              })
                                              document.getElementById("address").addEventListener("keydown", function(event) {
                                                if (event.key === "Enter") {
                                                  event.preventDefault();
                                                  function isValidUrl(string) {
                                                    try {
                                                      new URL(string);
                                                      return true;
                                                    } catch {
                                                      return false;
                                                    }
                                                  }
                                                  const query = document.getElementById("address").value.trim()
                                                  if (URL.canParse(query)) {
                                                    document.getElementById("address").value = ""
                                                    window.location.href = query
                                                  }
                                                }
                                              });
                                            </script>
                                          </div>
                                      </div>
                                  </body>
                                  </html>
                                  '
                                  $bytes = [System.Text.Encoding]::UTF8.GetBytes($htmlContent)
                                  $stream = New-Object System.IO.MemoryStream(,$bytes)
                                  
                                  # Custom response
                                  $response = $coreSender.Environment.CreateWebResourceResponse($stream, 200, "OK", "Content-Type: text/html; charset=utf-8")
                                  $reqArgs.Response = $response                            
                            }
                            elseif($domain -eq "settings")
                            {
                                  $path = $currentUri.AbsolutePath
                                  $pathContent = switch ($path) {
                                    "/extensions" {
                                        '
                                          <script>
                                            function chromestore()
                                            {
                                              let dis = document.querySelector("#chromestorepanel").style.display
                                              if (dis === "none")
                                              {
                                                document.querySelector("#chromestorepanel").style.display = "block"
                                              }
                                              else
                                              {
                                                document.querySelector("#chromestorepanel").style.display = "none"
                                              }
                                            }
                                            async function removeext(e)
                                            {
                                              let id = e.dataset.extid
                                              e.classList.add("button--loading")
                                              let res = await fetch("dwebplorer://command/removeextension?id="+id)
                                              e.classList.remove("button--loading")
                                              let json = await res.json()
                                              if (!json.nochange)
                                              {
                                                if (json.removeextension)
                                                {
                                                    let res = await fetch("dwebplorer://command/listextension")
                                                    let json = await res.json()
                                                    if (!json.nochange)
                                                    {
                                                      listext(json)
                                                    }
                                                }
                                              }
                                            }
                                            function listext(json){
                                              let arr = json
                                              let html = ""
                                              for(let item of arr)
                                              {
                                                if(item.IsEnabled && item.Name !== "Microsoft Clipboard Extension" && item.Name !== "Microsoft Edge PDF Viewer")
                                                {
                                                    let str = "<div style=margin-top:10px;margin-bottom:10px;border-radius:4px;border:1px;border-style:solid;border-color:#3D3D3D;padding-top:0.5rem;padding-bottom:0.5rem;padding-left:0.75rem;padding-right:0.75rem;><div style=float:left;>"+item.Name+"</div><div style=float:right;><button class=buttonspinner data-extid="+item.Id+" onclick=removeext(this)><span class=button__text>Remove</span></button></div><div style=clear:both;></div></div>"
                                                    html += str
                                                }
                                              }
                                              document.querySelector("#chromestorelist").innerHTML = html
                                            }
                                            async function installchromestore()
                                            {
                                              let val = document.querySelector("#chromestoreurl").value
                                              document.querySelector("#installchromestore").classList.add("button--loading")
                                              let res = await fetch("dwebplorer://command/installextension?url="+val)
                                              document.querySelector("#installchromestore").classList.remove("button--loading")
                                              let json = await res.json()
                                              if (!json.nochange)
                                              {
                                                document.querySelector("#chromestoreurl").value = ""
                                                listext(json)
                                              }
                                            }
                                            document.addEventListener("DOMContentLoaded",async ()=>{
                                              let res = await fetch("dwebplorer://command/listextension")
                                              let json = await res.json()
                                              if (!json.nochange)
                                              {
                                                listext(json)
                                              }
                                            })
                                          </script>
                                          <p>Extension Management</p>
                                          <div>
                                              <button class="buttonspinner" id="chromestore" onclick="chromestore()"><span class="button__text">Install from Chrome Web Store URL</span></button>
                                              <!--<button class="buttonspinner" id="file" onclick="file()"><span class="button__text">Install from file (.zip or .crx)</span></button>-->
                                              <div id="chromestorepanel" style="display:none;margin-top:10px;margin-bottom:10px;padding: 0.5rem 0.75rem;border-radius: 4px;border:1px solid #3D3D3D;">
                                                <input type="url" id="chromestoreurl" placeholder="https://chrome.google.com/webstore/detail/..." style="width: stretch;margin-bottom:5px;">
                                                <button class="buttonspinner" id="installchromestore" onclick="installchromestore()"><span class="button__text">Install</span></button>
                                              </div>
                                              <div id="chromestoremain" style="margin-top:10px;margin-bottom:10px;padding: 0.5rem 0.75rem;border-radius: 4px;border:1px solid #3D3D3D;">
                                                  <p>Installed extensions</p>
                                                  <div id="chromestorelist">
                                                  </div>
                                              </div>
                                          </div>
                                        '
                                    }
                                    "/about" {
                                        '
                                        <script>
                                          function homepage()
                                          {
                                            document.querySelector("#homepage").classList.add("button--loading");
                                            window.location.href = "ipfs://bafkreifi3i2qkmxm5uyrvtjvy3keklybhzp5kqzpbnyuhvajjqkw37g4cu/"
                                          }
                                          async function github()
                                          {
                                            document.querySelector("#github").classList.add("button--loading");
                                            await fetch("dwebplorer://command/github")
                                            document.querySelector("#github").classList.remove("button--loading");
                                          }
                                          async function update()
                                          {
                                            document.querySelector("#status").innerText = ""
                                            document.querySelector("#update").classList.add("button--loading");
                                            let res = await fetch("dwebplorer://command/update")
                                            let data = await res.json()
                                            if(data.update)
                                            {
                                              let info = "Successfully updated to version "+data.version
                                              document.querySelector("#status").innerText = info
                                            }
                                            else
                                            {
                                              let info = "Dwebplorer is up to date"
                                              document.querySelector("#status").innerText = info
                                            }
                                            document.querySelector("#update").classList.remove("button--loading");
                                          }
                                        </script>
                                        <div style="display:flex;flex-direction: column;flex-wrap: nowrap;align-content: center;justify-content: center;align-items: center;height:90vh;">
                                            <div style="background:#3D3D3D;border-radius:10px 10px 10px 10px;padding:30px;">
                                              <p>
                                                About</br></br>
                                                Dwebplorer '+$version+'</br>
                                                A Truly Decentralized P2P Web Browser</br>
                                                MIT License</br>
                                                Copyright (c) 2026 Nuzulul Zulkarnain</br></br>
                                                <button class="buttonspinner" id="homepage" onclick="homepage()"><span class="button__text">Homepage</span></button><button class="buttonspinner" id="update" onclick="update()"><span class="button__text">Check for update</span></button></br></br>
                                                <span id="status"></span>
                                              </p>
                                            </div>
                                        </div>'
                                    }
                                    default {
                                      '
                                        <script>

                                            window.location.href = "dwebplorer://settings/about"
                                        </script>
                                      '
                                    }
                                  }
                                  $htmlContent = '
                                  <!DOCTYPE html>
                                  <htmL>
                                  <header>
                                    <title>Settings</title>
                                    <style>
                                      body {
                                        font-family: Arial, Helvetica, sans-serif;
                                        font-size:1em;
                                        background:#333333;
                                        color:#ffffff;
                                      }
                                      
                                      a,a:visited {
                                        text-decoration:none;
                                        color: #0000EE;
                                      }
                                      
                                      .sidenav {
                                        height: 100%; 
                                        width: 160px; 
                                        position: fixed; 
                                        z-index: 1; 
                                        top: 0; 
                                        left: 0;
                                        background-color: #111; 
                                        overflow-x: hidden; 
                                        padding-top: 20px;
                                      }

                                      
                                      .sidenav a {
                                        padding: 6px 8px 6px 16px;
                                        text-decoration: none;
                                        font-size: 25px;
                                        color: #818181;
                                        display: block;
                                      }

                                      
                                      .sidenav a:hover {
                                        color: #f1f1f1;
                                      }

                                      
                                      .main {
                                        margin-left: 160px; 
                                        padding: 0px 10px;
                                      }

                                      
                                      @media screen and (max-height: 450px) {
                                        .sidenav {padding-top: 15px;}
                                        .sidenav a {font-size: 18px;}
                                      }
                                      
                                      .buttonspinner {
                                        position: relative;
                                        cursor:pointer;
                                      }

                                      .button__text {
                                        transition: all 0.2s;
                                      }

                                      .button--loading .button__text {
                                        visibility: hidden;
                                        opacity: 0;
                                      }

                                      .button--loading::after {
                                        content: "";
                                        position: absolute;
                                        width: 5px;
                                        height: 5px;
                                        top: 0;
                                        left: 0;
                                        right: 0;
                                        bottom: 0;
                                        margin: auto;
                                        border: 4px solid transparent;
                                        border-top-color: #111;
                                        border-radius: 50%;
                                        animation: button-loading-spinner 1s ease infinite;
                                      }

                                      @keyframes button-loading-spinner {
                                        from {
                                          transform: rotate(0turn);
                                        }

                                        to {
                                          transform: rotate(1turn);
                                        }
                                      }
                                    </style>
                                  </header>
                                  <body>
                                      <div class="sidenav">
                                        <a href="dwebplorer://settings/extensions">Extensions</a>
                                        <a href="dwebplorer://settings/about">About</a>
                                      </div>
                                      <div class="main">
                                        '+$pathContent+'
                                      </div>
                                  </body>
                                  </html>
                                  '
                                  $bytes = [System.Text.Encoding]::UTF8.GetBytes($htmlContent)
                                  $stream = New-Object System.IO.MemoryStream(,$bytes)
                                  
                                  # Custom response
                                  $response = $coreSender.Environment.CreateWebResourceResponse($stream, 200, "OK", "Content-Type: text/html; charset=utf-8")
                                  $reqArgs.Response = $response
                            }
                            elseif($domain -eq "command")
                            {
                                  $json  = '{"nochange":true}'
                                  
                                  $path = $currentUri.AbsolutePath
                                  if($path -eq "/github")
                                  {
                                      Start-Process "https://nuzulul.github.io/Dwebplorer/";
                                      $json = '{"github":true}'
                                  }
                                  elseif ($path -eq "/update")
                                  {
                                    $Uri = "https://raw.githubusercontent.com/nuzulul/Dwebplorer/refs/heads/main/Dwebplorer.bat"

                                    $rawContent = (Invoke-WebRequest -Uri $Uri -UseBasicParsing).Content

                                    ($rawContent -split "\r?\n") | Where-Object { $_ -ne "" } | ForEach-Object {
                                        if($_.StartsWith("`$VersionData"))
                                        {
                                            $newversion = $_.Split('"')[1]
                                            if([Version]$newversion -gt [Version]$version)
                                            {
                                                $AppFile = "$($env:LOCALAPPDATA)\narojilstudio\Dwebplorer\Dwebplorer.bat"
                                                Set-Content -Path $AppFile -Value $rawContent
                                                $VersionFile = "$($env:LOCALAPPDATA)\narojilstudio\Dwebplorer\Dwebplorer.version"
                                                Set-Content -Path $VersionFile -Value $newversion
                                                $json = '{"update":true,"version":"'+$newversion+'"}'
                                            }
                                        }
                                    }
                                  }
                                  elseif ($path -eq "/listextension")
                                  {
                                      $deferralcomplete = $false
                                      
                                      $listTask = $coreSender.Profile.GetBrowserExtensionsAsync()         
                                      $timer = New-Object System.Windows.Forms.Timer
                                      $timer.Interval = 25

                                      $timer.Tag = @{
                                          listTask = $listTask
                                          coreSender = $coreSender
                                          ReqArgs     = $reqArgs
                                          Deferral    = $deferral
                                          CreateMenu = $CreateMenu
                                      }

                                      $timer.add_Tick({
                                          param($t, $tickArgs)
                                          $ctx = $t.Tag
                                          if (-not $ctx.listTask.IsCompleted) { return }
                                          $t.Stop()
                                          try {
                                              $extensions = $ctx.listTask.GetAwaiter().GetResult()
                                              
                                              & $ctx.CreateMenu
                                              
                                              $json  = '{"nochange":true}'
                                              $extensionList = foreach ($ext in $extensions) {
                                                  [PSCustomObject]@{
                                                      Id        = $ext.Id
                                                      Name      = $ext.Name
                                                      IsEnabled = $ext.IsEnabled
                                                  }
                                              }
                                              $json = @($extensionList) | ConvertTo-Json -Depth 2
                                              
                                              $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
                                              $ms    = [System.IO.MemoryStream]::new($bytes)
                                              
                                              $req     = $ctx.reqArgs.Request
                                              $headers = $req.Headers
                                              $origin  = if ($headers.Contains('Origin')) { $headers.GetHeader('Origin') } else { '*' }

                                              $respHeaders = @(
                                                  'Content-Type: application/json; charset=utf-8'
                                                  "Access-Control-Allow-Origin: $origin"
                                                  'Vary: Origin'
                                              ) -join "`n"

                                              $ctx.reqArgs.Response = $ctx.coreSender.Environment.CreateWebResourceResponse(
                                                  $ms,
                                                  200,
                                                  'OK',
                                                  $respHeaders
                                              )
                                          }
                                          catch 
                                          { 
                                              Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show("Error: $($_.Exception.Message)");
                                          }
                                          finally {
                                              $ctx.Deferral.Complete()
                                              $t.Dispose()
                                          }
                                      })
                                      $timer.Start() 
                                  }
                                  elseif ($path -eq "/removeextension")
                                  {
                                    $params = [System.Web.HttpUtility]::ParseQueryString($currentUri.Query)
                                    if($params["id"] -ne "")
                                    {
                                        $deferralcomplete = $false
                                        $id = $params["id"]
                                        
                                        $listTask = $coreSender.Profile.GetBrowserExtensionsAsync()          
                                        $timer = New-Object System.Windows.Forms.Timer
                                        $timer.Interval = 25

                                        $timer.Tag = @{
                                            listTask = $listTask
                                            coreSender = $coreSender
                                            ReqArgs     = $reqArgs
                                            Deferral    = $deferral
                                            Id = $id
                                        }

                                        $timer.add_Tick({
                                            param($t, $tickArgs)
                                            $ctx = $t.Tag
                                            if (-not $ctx.listTask.IsCompleted) { return }
                                            $t.Stop()
                                            try {
                                                $extensions = $ctx.listTask.GetAwaiter().GetResult()
                                                
                                                $target = $null
                                                
                                                foreach ($ext in $extensions) {
                                                  if ($ext.Id -eq $ctx.Id) {
                                                    $target = $ext
                                                  }
                                                }
                                                
                                                $removeTask = $target.RemoveAsync()     
                                                $timer = New-Object System.Windows.Forms.Timer
                                                $timer.Interval = 25

                                                $timer.Tag = @{
                                                    removeTask = $removeTask
                                                    coreSender = $ctx.coreSender
                                                    ReqArgs     = $ctx.reqArgs
                                                    Deferral    = $ctx.deferral
                                                }

                                                $timer.add_Tick({
                                                    param($t, $tickArgs)
                                                    $ctx = $t.Tag
                                                    if (-not $ctx.removeTask.IsCompleted) { return }
                                                    $t.Stop()
                                                    try {
                                                        
                                                        $json  = '{"removeextension":true}'
                                                        
                                                        $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
                                                        $ms    = [System.IO.MemoryStream]::new($bytes)
                                                        
                                                        $req     = $ctx.reqArgs.Request
                                                        $headers = $req.Headers
                                                        $origin  = if ($headers.Contains('Origin')) { $headers.GetHeader('Origin') } else { '*' }

                                                        $respHeaders = @(
                                                            'Content-Type: application/json; charset=utf-8'
                                                            "Access-Control-Allow-Origin: $origin"
                                                            'Vary: Origin'
                                                        ) -join "`n"

                                                        $ctx.reqArgs.Response = $ctx.coreSender.Environment.CreateWebResourceResponse(
                                                            $ms,
                                                            200,
                                                            'OK',
                                                            $respHeaders
                                                        )
                                                    }
                                                    catch 
                                                    { 
                                                        Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show("Error: $($_.Exception.Message)");
                                                    }
                                                    finally {
                                                        $ctx.Deferral.Complete()
                                                        $t.Dispose()
                                                    }
                                                })
                                                $timer.Start() 
                                            }
                                            catch 
                                            { 
                                                $ctx.Deferral.Complete()
                                                Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show("Error: $($_.Exception.Message)");
                                            }
                                            finally {
                                                $t.Dispose()
                                            }
                                        })
                                        $timer.Start()
                                    }
                                  }
                                  elseif ($path -eq "/installextension")
                                  {
                                    $params = [System.Web.HttpUtility]::ParseQueryString($currentUri.Query)
                                    if($params["url"] -ne "" -and $params["url"].StartsWith("https://chromewebstore.google.com/detail/"))
                                    {
                                        $deferralcomplete = $false
                                        function Install-WebView2Extension {

                                              param(
                                                  [Parameter(Mandatory = $true)]
                                                  [string]$WebStoreUrl,

                                                  [string]$Destination = "$env:LOCALAPPDATA\narojilstudio\Dwebplorer\WebView2Extensions",

                                                  [string]$ChromeVersion = "131.0.0.0"
                                              )

                                              $ErrorActionPreference = "Stop"

                                              # Enable TLS 1.2 for Windows PowerShell 5.1
                                              [Net.ServicePointManager]::SecurityProtocol = `
                                                  [Net.ServicePointManager]::SecurityProtocol -bor `
                                                  [Net.SecurityProtocolType]::Tls12

                                              # Validate URL
                                              $uri = [uri]$WebStoreUrl

                                              if ($uri.Scheme -ne "https" -or
                                                  $uri.Host -ne "chromewebstore.google.com") {
                                                  throw "Invalid Chrome Web Store URL."
                                              }

                                              $extensionId = $uri.AbsolutePath.TrimEnd('/').Split('/')[-1]

                                              if ($extensionId -cnotmatch '^[a-p]{32}$') {
                                                  throw "Invalid extension ID."
                                              }

                                              # Prepare directories
                                              $extensionPath = Join-Path $Destination $extensionId
                                              $crxPath = Join-Path $Destination "$extensionId.crx"
                                              $zipPath = Join-Path $Destination "$extensionId.zip"
                                              $tempPath = Join-Path $Destination "$extensionId.tmp"

                                              New-Item -ItemType Directory -Force -Path $Destination |
                                                  Out-Null

                                              # Google CRX download URL
                                              $x = [uri]::EscapeDataString("id=$extensionId&uc")

                                              $downloadUrl = (
                                                  "https://clients2.google.com/service/update2/crx" +
                                                  "?response=redirect" +
                                                  "&prodversion=$ChromeVersion" +
                                                  "&acceptformat=crx2,crx3" +
                                                  "&x=$x"
                                              )

                                              Write-Host "Downloading: $extensionId"

                                              # Compatible with PowerShell 5.1 and 7
                                              Invoke-WebRequest `
                                                  -Uri $downloadUrl `
                                                  -OutFile $crxPath `
                                                  -UseBasicParsing

                                              # Read CRX
                                              $bytes = [System.IO.File]::ReadAllBytes($crxPath)

                                              if ($bytes.Length -lt 16) {
                                                  throw "Invalid CRX file."
                                              }

                                              $magic = [System.Text.Encoding]::ASCII.GetString(
                                                  $bytes, 0, 4
                                              )

                                              if ($magic -ne "Cr24") {
                                                  throw "Invalid CRX signature."
                                              }

                                              $version = [BitConverter]::ToUInt32($bytes, 4)

                                              switch ($version) {

                                                  2 {
                                                      $keyLength = [BitConverter]::ToUInt32($bytes, 8)
                                                      $sigLength = [BitConverter]::ToUInt32($bytes, 12)

                                                      $offset = [long]16 + $keyLength + $sigLength
                                                  }

                                                  3 {
                                                      $headerLength = [BitConverter]::ToUInt32($bytes, 8)

                                                      if ($headerLength -gt 16777216) {
                                                          throw "CRX3 header too large."
                                                      }

                                                      $offset = [long]12 + $headerLength
                                                  }

                                                  default {
                                                      throw "Unsupported CRX version: $version"
                                                  }
                                              }

                                              # Validate ZIP header
                                              if ($offset -lt 0 -or
                                                  $offset + 4 -gt $bytes.Length) {
                                                  throw "Invalid ZIP offset."
                                              }

                                              $i = [int]$offset

                                              if ($bytes[$i] -ne 0x50 -or
                                                  $bytes[$i + 1] -ne 0x4B -or
                                                  $bytes[$i + 2] -ne 0x03 -or
                                                  $bytes[$i + 3] -ne 0x04) {
                                                  throw "Invalid ZIP payload."
                                              }

                                              # Extract ZIP payload
                                              $zipLength = $bytes.Length - $i
                                              $zipBytes = New-Object byte[] $zipLength

                                              [Array]::Copy(
                                                  $bytes,
                                                  $i,
                                                  $zipBytes,
                                                  0,
                                                  $zipLength
                                              )

                                              [System.IO.File]::WriteAllBytes(
                                                  $zipPath,
                                                  $zipBytes
                                              )

                                              # Extract files
                                              if (Test-Path $tempPath) {
                                                  Remove-Item $tempPath -Recurse -Force
                                              }

                                              Expand-Archive `
                                                  -Path $zipPath `
                                                  -DestinationPath $tempPath `
                                                  -Force

                                              # Validate manifest
                                              $manifestPath = Join-Path $tempPath "manifest.json"

                                              if (!(Test-Path $manifestPath)) {
                                                  throw "manifest.json not found."
                                              }

                                              $manifest = Get-Content $manifestPath -Raw |
                                                  ConvertFrom-Json

                                              if (!$manifest.manifest_version) {
                                                  throw "Invalid extension manifest."
                                              }

                                              # Move extracted files
                                              if (Test-Path $extensionPath) {
                                                  Remove-Item $extensionPath -Recurse -Force
                                              }

                                              Move-Item $tempPath $extensionPath

                                              # Cleanup
                                              Remove-Item $crxPath, $zipPath -Force

                                              Write-Host ""
                                              Write-Host "Extension downloaded successfully."
                                              Write-Host "Name: $($manifest.name)"
                                              Write-Host "Version: $($manifest.version)"
                                              Write-Host "Manifest Version: $($manifest.manifest_version)"
                                              Write-Host "Path: $extensionPath"

                                              # Return path
                                              #Write-Output $extensionPath
                                              return $extensionPath
                                        }
                                        
                                        $extensionPath = Install-WebView2Extension -WebStoreUrl $params["url"]
                                        
                                        $addTask = $coreSender.Profile.AddBrowserExtensionAsync($extensionPath)          
                                        $timer = New-Object System.Windows.Forms.Timer
                                        $timer.Interval = 25

                                        $timer.Tag = @{
                                            addTask = $addTask
                                            coreSender = $coreSender
                                            ReqArgs     = $reqArgs
                                            Deferral    = $deferral
                                            CreateMenu = $CreateMenu
                                        }

                                        $timer.add_Tick({
                                            param($t, $tickArgs)
                                            $ctx = $t.Tag
                                            if (-not $ctx.addTask.IsCompleted) { return }
                                            $t.Stop()
                                            try {
                                                $addedExt = $ctx.addTask.GetAwaiter().GetResult()
                                                #Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show("Added Extension: $($addedExt.Name) ($($addedExt.Id))");
                                                
                                                $listTask = $ctx.coreSender.Profile.GetBrowserExtensionsAsync()         
                                                $timer = New-Object System.Windows.Forms.Timer
                                                $timer.Interval = 25

                                                $timer.Tag = @{
                                                    listTask = $listTask
                                                    coreSender = $ctx.coreSender
                                                    ReqArgs     = $ctx.reqArgs
                                                    Deferral    = $ctx.deferral
                                                    CreateMenu = $ctx.CreateMenu
                                                }

                                                $timer.add_Tick({
                                                    param($t, $tickArgs)
                                                    $ctx = $t.Tag
                                                    if (-not $ctx.listTask.IsCompleted) { return }
                                                    $t.Stop()
                                                    try {
                                                        $extensions = $ctx.listTask.GetAwaiter().GetResult()
                                                        #Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show("Total Extensions Found: $($extensions.Count)");
                                                        
                                                        & $ctx.CreateMenu
                                                        
                                                        $json  = '{"nochange":true}'
                                                        $extensionList = foreach ($ext in $extensions) {
                                                            [PSCustomObject]@{
                                                                Id        = $ext.Id
                                                                Name      = $ext.Name
                                                                IsEnabled = $ext.IsEnabled
                                                            }
                                                        }
                                                        $json = @($extensionList) | ConvertTo-Json -Depth 2
                                                        
                                                        $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
                                                        $ms    = [System.IO.MemoryStream]::new($bytes)
                                                        
                                                        $req     = $ctx.reqArgs.Request
                                                        $headers = $req.Headers
                                                        $origin  = if ($headers.Contains('Origin')) { $headers.GetHeader('Origin') } else { '*' }

                                                        $respHeaders = @(
                                                            'Content-Type: application/json; charset=utf-8'
                                                            "Access-Control-Allow-Origin: $origin"
                                                            'Vary: Origin'
                                                        ) -join "`n"

                                                        $ctx.reqArgs.Response = $ctx.coreSender.Environment.CreateWebResourceResponse(
                                                            $ms,
                                                            200,
                                                            'OK',
                                                            $respHeaders
                                                        )
                                                    }
                                                    catch 
                                                    { 
                                                        Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show("Error: $($_.Exception.Message)");
                                                    }
                                                    finally {
                                                        $ctx.Deferral.Complete()
                                                        $t.Dispose()
                                                    }
                                                })
                                                $timer.Start() 
                                            }
                                            catch 
                                            { 
                                                $ctx.Deferral.Complete()
                                                Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show("Error: $($_.Exception.Message)");
                                            }
                                            finally {
                                                $t.Dispose()
                                            }
                                        })
                                        $timer.Start() 
                                    }
                                    else
                                    {
                                      [System.Windows.Forms.MessageBox]::Show($Query,"Error")
                                    }
                                  }
                                  
                                  $req     = $reqArgs.Request
                                  $headers = $req.Headers
                                  $origin  = if ($headers.Contains('Origin')) { $headers.GetHeader('Origin') } else { '*' }

                                  if ($req.Method -eq 'OPTIONS') {
                                      $corsHeaders = @(
                                          "Access-Control-Allow-Origin: $origin"
                                          'Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS'
                                          'Access-Control-Allow-Headers: Content-Type, Authorization'
                                          'Access-Control-Max-Age: 86400'
                                          'Vary: Origin'
                                      ) -join "`n"

                                      $reqArgs.Response = $coreSender.Environment.CreateWebResourceResponse(
                                          $null,
                                          204,
                                          'No Content',
                                          $corsHeaders
                                      )
                                      return
                                  }

                                  $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
                                  $ms    = [System.IO.MemoryStream]::new($bytes)

                                  $respHeaders = @(
                                      'Content-Type: application/json; charset=utf-8'
                                      "Access-Control-Allow-Origin: $origin"
                                      'Vary: Origin'
                                  ) -join "`n"

                                  $reqArgs.Response = $coreSender.Environment.CreateWebResourceResponse(
                                      $ms,
                                      200,
                                      'OK',
                                      $respHeaders
                                  )

                            }

                      }
                      elseif ($currentUri.Scheme -eq "ipfs" -or $currentUri.Scheme -eq "ipns")
                      {                            
                            $deferralcomplete = $false
                            $targetUri = $reqArgs.Request.Uri
                            $scheme = $currentUri.Scheme

                            # Start non-blocking background PowerShell Runspace
                            $ps = [PowerShell]::Create()
                            $null = $ps.AddScript({
                                param($uri,$scheme,$proxyaddress)
                                $uriBuilder = [System.UriBuilder]$uri
                                $uriBuilder.Host = $uriBuilder.Host+"."+$scheme+".localhost"
                                $uriBuilder.Scheme = "http"
                                $targetUri = $uriBuilder.Uri.AbsoluteUri
                                $response = Invoke-WebRequest -Uri $targetUri -Proxy $proxyaddress -UseBasicParsing
                                [byte[]]$buffer = $response.RawContentStream.ToArray()
                                $contentType = $response.Headers['Content-Type'] | Select-Object -First 1
                                $object = [ordered]@{
                                    buffer  = $buffer
                                    contentType = $contentType
                                }
                                return $object
                            }).AddArgument($targetUri).AddArgument($scheme).AddArgument($proxyaddress)

                            $asyncResult = $ps.BeginInvoke()

                            # Poll completion inside the active WinForms message loop (runs on UI thread)
                            $timer = New-Object System.Windows.Forms.Timer
                            $timer.Interval = 25 # Check every 25ms without blocking UI

                            # Store per-request state in Tag so concurrent requests don't collide
                            $timer.Tag = @{
                                PS          = $ps
                                AsyncResult = $asyncResult
                                ReqArgs     = $reqArgs
                                Deferral    = $deferral
                                CoreSender  = $coreSender
                                Source      = $sender.Source
                                Url         = $reqArgs.Request.Uri
                            }

                            $timer.add_Tick({
                                param($t, $tickArgs)
                                $ctx = $t.Tag

                                # Still running in background? Exit tick immediately so UI stays responsive
                                if (-not $ctx.AsyncResult.IsCompleted) { return }

                                # Stop timer right away so it doesn't fire again
                                $t.Stop()

                                try {
                                    # Retrieve result from background Runspace
                                    $object = $ctx.PS.EndInvoke($ctx.AsyncResult) | Select-Object -First 1

                                    if ($object) {
                                        $stream = [System.IO.MemoryStream]::new($object.buffer)
                                        $contentType = $object.contentType

                                        $ctx.ReqArgs.Response = $ctx.CoreSender.Environment.CreateWebResourceResponse(
                                            $stream,
                                            200,
                                            "OK",
                                            "Content-Type: $($contentType)"
                                        )
                                    }
                                }
                                catch {
                                    #Write-Host "WebResourceRequested Error: $($_.Exception.Message)" -ForegroundColor Red   
                                    if($ctx.Url -eq $ctx.Source){
                                        $errStream = [System.IO.MemoryStream]::new([System.Text.Encoding]::UTF8.GetBytes($_.Exception.Message))
                                        $ctx.ReqArgs.Response = $ctx.CoreSender.Environment.CreateWebResourceResponse(
                                            #$errStream, 502, "Bad Gateway", "Content-Type: text/plain"
                                            $null,502,"Bad Gateway",$null
                                        )  
                                    }else{
                                        #[System.Windows.Forms.MessageBox]::Show($ctx.ReqArgs.RequestedSourceKind)
                                        $ctx.ReqArgs.Response = $ctx.CoreSender.Environment.CreateWebResourceResponse(
                                            $null,502,"Bad Gateway",$null
                                        )
                                    }                              
                                }
                                finally {
                                    # Always complete deferral and clean up resources
                                    $ctx.Deferral.Complete()
                                    $ctx.PS.Dispose()
                                    $t.Dispose()
                                }
                            })

                            $timer.Start()
                      }                      
                      elseif ($currentUri.Scheme -eq "ipfs3")
                      {
                            $uriBuilder = [System.UriBuilder]$reqArgs.Request.Uri
                            $uriBuilder.Host = $uriBuilder.Host+".ipfs.localhost"
                            $uriBuilder.Scheme = "http"
                            $targetUri = $uriBuilder.Uri.AbsoluteUri
                            $response = Invoke-WebRequest -Uri $targetUri -Proxy $proxyaddress -UseBasicParsing
                            $memoryStream = $response.RawContentStream
                            $memoryStream.Position = 0
                            $contentType = $response.Headers['Content-Type'] | Select-Object -First 1
                            $response = $coreSender.Environment.CreateWebResourceResponse($memoryStream, 200, "OK", "Content-Type: $($contentType)")
                            $reqArgs.Response = $response 
                      }
                      elseif ($currentUri.Scheme -eq "ipfs2") 
                      {
                            $uriBuilder = [System.UriBuilder]$reqArgs.Request.Uri
                            $uriBuilder.Host = $uriBuilder.Host+".ipfs.localhost"
                            $uriBuilder.Scheme = "http"
                            $targetUri = $uriBuilder.Uri.AbsoluteUri
                            
                            $method = [System.Net.Http.HttpMethod]::new([string]$reqArgs.Request.Method)
                            $reqMsg = [System.Net.Http.HttpRequestMessage]::new($method, $targetUri)

                            # Copy Request Headers
                            foreach ($header in $reqArgs.Request.Headers) {
                                [void]$reqMsg.Headers.TryAddWithoutValidation($header.Key, $header.Value)
                            }

                            # Copy Body Content (for POST/PUT)
                            if ($null -ne $reqArgs.Request.Content) {
                                $reqMsg.Content = [System.Net.Http.StreamContent]::new($reqArgs.Request.Content)
                            }

                            # Send through proxy
                            $respMsg = $client.SendAsync($reqMsg).GetAwaiter().GetResult()
                            $respStream = $respMsg.Content.ReadAsStreamAsync().GetAwaiter().GetResult()

                            # Build Response Headers
                            $headerLines = [System.Collections.Generic.List[string]]::new()
                            $headerLines.Add("Access-Control-Allow-Origin: *")

                            foreach ($h in $respMsg.Headers) {
                                $headerLines.Add("$($h.Key): $($h.Value -join ', ')")
                            }
                            foreach ($h in $respMsg.Content.Headers) {
                                $headerLines.Add("$($h.Key): $($h.Value -join ', ')")
                            }

                            $reason = if ([string]::IsNullOrEmpty($respMsg.ReasonPhrase)) { "OK" } else { $respMsg.ReasonPhrase }

                            # Assign response back to $eventArgs
                            $reqArgs.Response = $sender.CoreWebView2.Environment.CreateWebResourceResponse(
                                $respStream,
                                [int]$respMsg.StatusCode,
                                $reason,
                                ($headerLines -join "`r`n")
                            )
                                              
                      }
                    }
                    catch
                    {
                          # Return 502 Bad Gateway if the HTTP request fails
                          $errStream = [System.IO.MemoryStream]::new([System.Text.Encoding]::UTF8.GetBytes($_.Exception.Message))
                          $reqArgs.Response = $sender.CoreWebView2.Environment.CreateWebResourceResponse(
                              $errStream, 502, "Bad Gateway", "Content-Type: text/plain"
                          )                
                    }
                    finally
                    {
                        if($deferralcomplete)
                        {
                            $deferral.Complete()
                        }
                    }
                }.GetNewClosure())
                
            }
            else
            {
                Write-Host $e.InitializationException.Message
                [System.Windows.Forms.MessageBox]::Show($e.InitializationException.Message)
            }        
        }.GetNewClosure()) 

        $webview.EnsureCoreWebView2Async($envObj)    
        
        $txtUrl.Text = $Url      
        $webview.Source = [System.Uri]$Url        
    }
    
    $form.add_Shown({ 
    
        $RegPath = "HKCU:\Software\Dwebplorer"
        $Url = $null
        if (Test-Path $RegPath) {
            $Config = Get-ItemProperty -Path $RegPath
            $Url = $Config.Url
        } 
    
        #[System.Windows.Forms.MessageBox]::Show($ArgumentData+":"+$Url)
        
        # Waiting for kubo node ready or timout 5 seconds
        $script:LoadingCounter = 0 
        while(-not $hash.KuboGateway)
        {
            $script:LoadingCounter++
            if($script:LoadingCounter -eq 5)
            {
                break
            }
            Start-Sleep -Seconds 1
        }
        
        if($ArgumentData -eq "")
        {
            & $AddNewTab -Url $HomePage
        }
        elseif ($ArgumentData.StartsWith("-"))
        {
            & $AddNewTab -Url $HomePage
        }
        elseif(([System.Uri]$ArgumentData).AbsoluteURI -ne $null -or $Url)
        {
            if(([System.Uri]$ArgumentData).AbsoluteURI)
            {
              & $AddNewTab -Url $ArgumentData
            }
            else
            {
              & $AddNewTab -Url $Url
            }
            
            $KeyPath = "HKCU:\Software\Dwebplorer"
            $ValueName = "Url"
            if (Get-ItemProperty -Path $KeyPath -Name $ValueName -ErrorAction SilentlyContinue) {
                Remove-ItemProperty -Path $KeyPath -Name $ValueName -Force
            }
        }
        else
        {
            & $AddNewTab -Url $HomePage
        }
        
    })
      
    $hash.Form = $form

    [void]$form.ShowDialog()
    
    if($hash.Log)
    {
      Stop-Transcript
    }
    
    try {
        Stop-Process -Id $hash.KuboDaemonID -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Host $_.Exception.Message
    }    
    
    $hash.Shutdown = $true
    while($hash.Shutdown)
    {
        Start-Sleep -Seconds 1
        $Uri = "http://exit.server.localhost"
        $Proxy = "http://127.0.0.1:"+$hash.Port
        Invoke-RestMethod -Uri $Uri -Proxy $Proxy                    
    }    
    
    
    exit    
  
}



#########################################################################################
### (20261207) Main Program and Listener
#########################################################################################
$runspacePool = [runspacefactory]::CreateRunspacePool(1, 50)
$runspacePool.ApartmentState = "STA"
$runspacePool.Open()
$jobs = [System.Collections.Generic.List[hashtable]]::new()

# Create sync object between main handler and browser window
$hash = [HashTable]::Synchronized(@{})
$hash.Form = $null 
$hash.Port = $null
$hash.Shutdown = $null
$hash.Message = $null
$hash.Log = $false
$hash.Icon = Get-ShellIcon -Index 014
$hash.KuboGateway = $null
$hash.KuboDaemonID = $null
$hash.ShellFileName = $ShellFileName
$hash.ScriptFileData = $ScriptFileData
$hash.ArgumentData = $ArgumentData
$hash.ParamData = $ParamData
$hash.Version = $VersionData

$store = [HashTable]::Synchronized(@{})

# Create browser window
$ps = [powershell]::Create().AddScript($BrowserWindow).AddArgument($hash)
$ps.RunspacePool = $runspacePool
$jobs.Add(@{
    Pipe   = $ps
    Handle = $ps.BeginInvoke()
})

# Create listener with auto port
$listener = $null
while($true)
{
  $random = Get-Random -Minimum 49152 -Maximum 65535
  $listenerTemp = [System.Net.HttpListener]::new()
  $listenerTemp.Prefixes.Add("http://127.0.0.1:"+$random+"/")
  try
  {
    $listenerTemp.Start()
    $listener = $listenerTemp
    $hash.Port = $random
    # Save port to registry
    $RegPath = "HKCU:\Software\Dwebplorer"
    if (-not (Test-Path $RegPath)) {
        New-Item -Path $RegPath -Force | Out-Null
    }
    New-ItemProperty -Path $RegPath -Name "Port" -Value $random -PropertyType String -Force | Out-Null    
    Write-Host "Local Proxy Server running on http://127.0.0.1:"+$random
    Write-Host "Press Ctrl+C to stop"
    break
  }
  catch
  {
    # Do nothing
  }
}


#########################################################################################
### (20261207) Main Request Handler
#########################################################################################
$requestHandler = {
    param($hash,$store,$Context)
    
    if($hash.Log)
    {
      $ErrorActionPreference="SilentlyContinue"
      Stop-Transcript | out-null
      $ErrorActionPreference="Continue"
      Start-Transcript -path "$($env:LOCALAPPDATA)\narojilstudio\Dwebplorer\log\ps1-log.txt" -append  
    }        
    
    ### (20261215) Nostr Bech32 Decorder Encoder ########################################

    $script:Charset = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"
    $script:Generator = @(0x3b6a57b2, 0x26508e6d, 0x1ea119fa, 0x3d4233dd, 0x2a1462b3)

    function Get-Bech32Polymod {
        param([int[]]$Values)
        $chk = 1
        foreach ($v in $Values) {
            $b = $chk -shr 25
            $chk = (($chk -band 0x1ffffff) -shl 5) -bxor $v
            for ($i = 0; $i -lt 5; $i++) {
                if ((($b -shr $i) -band 1) -ne 0) {
                    $chk = $chk -bxor $script:Generator[$i]
                }
            }
        }
        return $chk
    }

    function Expand-Bech32Hrp {
        param([string]$Hrp)
        $ret = New-Object System.Collections.Generic.List[int]
        foreach ($c in $Hrp.ToCharArray()) {
            $ret.Add(([int][char]$c) -shr 5)
        }
        $ret.Add(0)
        foreach ($c in $Hrp.ToCharArray()) {
            $ret.Add(([int][char]$c) -band 31)
        }
        return $ret.ToArray()
    }

    function Convert-Bits {
        param(
            [byte[]]$Data,
            [int]$FromBits,
            [int]$ToBits,
            [bool]$Pad = $true
        )
        $acc = 0
        $bits = 0
        $ret = New-Object System.Collections.Generic.List[byte]
        $maxv = (1 -shl $ToBits) - 1
        $maxAcc = (1 -shl ($FromBits + $ToBits - 1)) - 1

        foreach ($value in $Data) {
            if (($value -lt 0) -or (($value -shr $FromBits) -ne 0)) {
                throw "Invalid data value: $value"
            }
            $acc = (($acc -shl $FromBits) -bor $value) -band $maxAcc
            $bits += $FromBits
            while ($bits -ge $ToBits) {
                $bits -= $ToBits
                $ret.Add([byte](($acc -shr $bits) -band $maxv))
            }
        }

        if ($Pad) {
            if ($bits -gt 0) {
                $ret.Add([byte](($acc -shl ($ToBits - $bits)) -band $maxv))
            }
        } elseif (($bits -ge $FromBits) -or ((($acc -shl ($ToBits - $bits)) -band $maxv) -ne 0)) {
            throw "Invalid padding bits"
        }

        return $ret.ToArray()
    }

    function ConvertTo-Bech32 {
        param(
            [Parameter(Mandatory)][string]$Hrp,
            [Parameter(Mandatory)][byte[]]$Data, # 5-bit words (0-31)
            [ValidateSet("Bech32", "Bech32m")][string]$Spec = "Bech32"
        )
        $Hrp = $Hrp.ToLowerInvariant()
        $const = if ($Spec -eq "Bech32m") { 0x2bc830a3 } else { 1 }
        
        $values = @(Expand-Bech32Hrp -Hrp $Hrp) + $Data + @(0, 0, 0, 0, 0, 0)
        $polymod = (Get-Bech32Polymod -Values $values) -bxor $const

        $sb = New-Object System.Text.StringBuilder
        [void]$sb.Append($Hrp).Append('1')
        foreach ($d in $Data) {
            [void]$sb.Append($script:Charset[$d])
        }
        for ($i = 0; $i -lt 6; $i++) {
            $idx = ($polymod -shr (5 * (5 - $i))) -band 31
            [void]$sb.Append($script:Charset[$idx])
        }
        return $sb.ToString()
    }

    function ConvertFrom-Bech32 {
        param([Parameter(Mandatory)][string]$BechString)

        if ($BechString.Length -lt 8 -or $BechString.Length -gt 90) {
            throw "Invalid Bech32 string length."
        }
        if (($BechString -ceq $BechString.ToLowerInvariant()) -eq $false -and 
            ($BechString -ceq $BechString.ToUpperInvariant()) -eq $false) {
            throw "Mixed case is not allowed in Bech32."
        }

        $lower = $BechString.ToLowerInvariant()
        $pos = $lower.LastIndexOf('1')
        if ($pos -lt 1 -or ($pos + 7) -gt $lower.Length) {
            throw "Invalid separator position."
        }

        $hrp = $lower.Substring(0, $pos)
        $dataPart = $lower.Substring($pos + 1)
        $data = New-Object System.Collections.Generic.List[int]

        foreach ($c in $dataPart.ToCharArray()) {
            $idx = $script:Charset.IndexOf($c)
            if ($idx -eq -1) { throw "Invalid character '$c' in data part." }
            $data.Add($idx)
        }

        $checkValues = @(Expand-Bech32Hrp -Hrp $hrp) + $data.ToArray()
        $polymod = Get-Bech32Polymod -Values $checkValues

        $spec = switch ($polymod) {
            1 { "Bech32" }
            0x2bc830a3 { "Bech32m" }
            default { throw "Invalid Bech32 checksum." }
        }

        $payloadWords = [byte[]]($data.GetRange(0, $data.Count - 6).ToArray())
        return [PSCustomObject]@{
            Hrp   = $hrp
            Words = $payloadWords
            Spec  = $spec
        }
    }

    ### (20261215) Nostr Domain System Resolver #########################################
    
    function Get-NostrEvent {
        param(
          [string]$hex,
          [string[]]$Relays,
          [object]$Filter
        )

        # filter subscribe event
        $FilterJson = ($Filter | ConvertTo-Json -Compress -Depth 5)

        # Queue Thread-Safe with PS 5.1
        $EventQueue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[PSObject]'
        $SeenEventIds = New-Object 'System.Collections.Generic.HashSet[string]'

        # block
        $WorkerScript = {
            param($RelayUrl, $FilterJson, $Queue, $ctsToken)
            
            ### (20261216) Nostr Event Verifier #################################################
            
            function ConvertFrom-Hex {
                param([string]$Hex)
                $bytes = New-Object byte[] ($Hex.Length / 2)
                for ($i = 0; $i -lt $Hex.Length; $i += 2) {
                    $bytes[$i / 2] = [Convert]::ToByte($Hex.Substring($i, 2), 16)
                }
                return $bytes
            }

            function ConvertTo-NostrCanonicalJson {
                param($PayloadArray)
                
                $rawJson = ConvertTo-Json -InputObject $PayloadArray -Compress -Depth 100

                return [System.Text.RegularExpressions.Regex]::Replace($rawJson, '\\u([0-9a-fA-F]{4})', {
                    param($match)
                    $code = [Convert]::ToInt32($match.Groups[1].Value, 16)
                    if ($code -ge 0x20) { return [char]$code }
                    return $match.Value
                })
            }

            function Test-NostrEvent {
                param (
                    [Parameter(Mandatory=$true)]
                    [string]$EventJson
                )

                $ev = $EventJson | ConvertFrom-Json

                $tags = @()
                foreach ($t in $ev.tags) {
                    $tags += ,(@($t))
                }

                # NIP-01 format
                $payloadArray = @(
                    0,
                    [string]$ev.pubkey,
                    [long]$ev.created_at,
                    [int]$ev.kind,
                    $tags,
                    [string]$ev.content
                )
                $serialized = ConvertTo-NostrCanonicalJson -PayloadArray $payloadArray

                # SHA-256 Event ID verification
                $sha256 = [System.Security.Cryptography.SHA256]::Create()
                $bytes = [System.Text.Encoding]::UTF8.GetBytes($serialized)
                $hashBytes = $sha256.ComputeHash($bytes)
                $computedId = ([System.BitConverter]::ToString($hashBytes) -replace '-', '').ToLower()

                if ($computedId -ne $ev.id.ToLower()) {
                    Write-Warning "ID does not match!`nCalculated : $computedId`nEvent ID : $($ev.id)"
                    return $false
                }

                # BIP340 Schnorr Signature verification
                try {
                    $pubKeyBytes = ConvertFrom-Hex -Hex $ev.pubkey
                    $sigBytes    = ConvertFrom-Hex -Hex $ev.sig
                    return [Bip340Verifier]::Verify($pubKeyBytes, $hashBytes, $sigBytes)
                }
                catch {
                    Write-Warning "Error during signature verification: $_"
                    return $false
                }
            }

            $SubId = "ps51-" + (Get-Random -Minimum 10000 -Maximum 99999)
            $Client = New-Object System.Net.WebSockets.ClientWebSocket
            #$CancellationToken = [System.Threading.CancellationToken]::None
            $CancellationToken = $ctsToken

            try {
                # timeout connection 10 s
                $ConnectTask = $Client.ConnectAsync([Uri]$RelayUrl, $CancellationToken)
                if (-not $ConnectTask.Wait(10000)) {
                    throw "Timeout $RelayUrl"
                }

                $Queue.Enqueue([PSCustomObject]@{ Type = "STATUS"; Relay = $RelayUrl; Message = "Connected" })

                # send REQ
                $ReqPayload = "[`"REQ`",`"$SubId`",$FilterJson]"
                $Bytes = [System.Text.Encoding]::UTF8.GetBytes($ReqPayload)
                $SendSegment = New-Object 'System.ArraySegment[byte]' -ArgumentList @(,$Bytes)
                $Client.SendAsync($SendSegment, [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $CancellationToken).GetAwaiter().GetResult()

                # Loop reading incoming data
                $Buffer = New-Object byte[] 65536
                $Stream = New-Object System.IO.MemoryStream

                while ($Client.State -eq 'Open') {
                    $Stream.SetLength(0)
                    do {
                        $RecvSegment = New-Object 'System.ArraySegment[byte]' -ArgumentList @(,$Buffer)
                        $Result = $Client.ReceiveAsync($RecvSegment, $CancellationToken).GetAwaiter().GetResult()
                        if ($Result.MessageType -eq 'Close') { return }
                        $Stream.Write($Buffer, 0, $Result.Count)
                    } while (-not $Result.EndOfMessage)

                    $RawJson = [System.Text.Encoding]::UTF8.GetString($Stream.ToArray())
                    $Msg = $RawJson | ConvertFrom-Json
                    
                    $compactJson = ConvertTo-Json -InputObject $Msg[2] -Depth 10 -Compress
                    $isValid = Test-NostrEvent -EventJson $compactJson
                    
                    if(-not $isValid)
                    {
                      continue
                    }

                    switch ($Msg[0]) {
                        "EVENT" {
                            $Queue.Enqueue([PSCustomObject]@{
                                Type  = "EVENT"
                                Relay = $RelayUrl
                                Event = $Msg[2]
                            })
                            break
                            return
                        }
                        "EOSE" {
                            $Queue.Enqueue([PSCustomObject]@{ Type = "STATUS"; Relay = $RelayUrl; Message = "EOSE (Finished loading history)" })
                            break
                            return
                        }
                        "NOTICE" {
                            $Queue.Enqueue([PSCustomObject]@{ Type = "NOTICE"; Relay = $RelayUrl; Message = $Msg[1] })
                            break
                            return
                        }
                        default  { 
                            break
                            return 
                        }
                    }
                }
            }
            catch {
                $Queue.Enqueue([PSCustomObject]@{ Type = "ERROR"; Relay = $RelayUrl; Message = $_.Exception.Message })
            }
            finally {
                if ($Client.State -eq 'Open') {
                    try {
                        $CloseReq = "[`"CLOSE`",`"$SubId`"]"
                        $CloseBytes = [System.Text.Encoding]::UTF8.GetBytes($CloseReq)
                        $CloseSegment = New-Object 'System.ArraySegment[byte]' -ArgumentList @(,$CloseBytes)
                        $Client.SendAsync($CloseSegment, [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $CancellationToken).GetAwaiter().GetResult()
                        $Client.CloseAsync([System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure, "Finish", $CancellationToken).GetAwaiter().GetResult()
                    } catch {}
                }
                $Client.Dispose()
            }
        }

        # create RunspacePool
        $RunspacePool = [RunspaceFactory]::CreateRunspacePool(1, $Relays.Count)
        $RunspacePool.Open()

        $Workers = New-Object System.Collections.ArrayList
        
        $cts = [System.Threading.CancellationTokenSource]::new()

        foreach ($Relay in $Relays) {
            $PSInstance = [PowerShell]::Create()
            $PSInstance.RunspacePool = $RunspacePool
            [void]$PSInstance.AddScript($WorkerScript).AddArgument($Relay).AddArgument($FilterJson).AddArgument($EventQueue).AddArgument($cts.Token)

            [void]$Workers.Add([PSCustomObject]@{
                Instance = $PSInstance
                Handle   = $PSInstance.BeginInvoke()
                Relay    = $Relay
            })
        }

        Write-Host "Initiating connection to $($Relays.Count) ... (Press Ctrl+C to stop)`n" -ForegroundColor Yellow

        $events = [System.Collections.Generic.List[object]]::new()

        # Main thread for reading the queue & filtering out duplicates
        try {
            $Item = $null
            $timeoutSeconds = 10
            $endTime = (Get-Date).AddSeconds($timeoutSeconds)
            while ($true) {
                if((Get-Date) -ge $endTime)
                {
                    Write-Host "Timeout"
                    break
                }
                elseif ($EventQueue.TryDequeue([ref]$Item)) {
                    switch ($Item.Type) {
                        "EVENT" {
                            $Ev = $Item.Event
                            if ($SeenEventIds.Add($Ev.id)) {
                                $HostName = ([Uri]$Item.Relay).Host
                                $ShortPubkey = $Ev.pubkey.Substring(0, 8)
                                Write-Host "[$HostName] [$ShortPubkey...] $($Ev.content)" -ForegroundColor Cyan
                                Write-Host ("-" * 60) -ForegroundColor DarkGray
                                $events.Add($Ev)
                            }
                        }
                        "STATUS" {
                            Write-Host "[INFO] $($Item.Relay): $($Item.Message)" -ForegroundColor Green
                        }
                        "NOTICE" {
                            Write-Host "[NOTICE] $($Item.Relay): $($Item.Message)" -ForegroundColor DarkYellow
                        }
                        "ERROR" {
                            Write-Host "[ERROR] $($Item.Relay): $($Item.Message)" -ForegroundColor Red
                        }
                    }
                }
                else 
                {
                    $completed = $true
                    foreach ($Worker in $Workers) {
                        if($Worker.Instance.InvocationStateInfo.State -eq "Running")
                        {
                          $completed = $false
                        }
                    }
                    if($completed)
                    {
                        break
                    }        
                    Start-Sleep -Milliseconds 50
                }
            }
        }
        catch
        {
            Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show($_.Exception.Message);
        }
        finally {
            Write-Host "`nStop all Runspaces and close connections..." -ForegroundColor Yellow
            $cts.Cancel()
            foreach ($Worker in $Workers) {
                $Worker.Instance.Stop()
                $Worker.Instance.Dispose()
            }
            $RunspacePool.Close()
            $RunspacePool.Dispose()            
            
            <#$null = [System.Threading.Tasks.Task]::Run([Action]{
                foreach ($Worker in $Workers) {
                  $Worker.Instance.Stop()
                  $Worker.Instance.Dispose()
                }
                $RunspacePool.Close()
                $RunspacePool.Dispose()
            })#>
            
            Write-Host "Finished."
        }
            
        $newestEvent = $events | Sort-Object -Property created_at -Descending | Select-Object -First 1
        
        return $newestEvent
    }
    
    function Get-ContentHash {
        param([string]$hex)
        
        $DefaultRelays = @(
            "wss://relay.damus.io",
            "wss://nos.lol",
            "wss://relay.snort.social",
            "wss://nostr.bitcoiner.social",
            "wss://nostr.mom",
            "wss://relay.ditto.pub",
            "wss://offchain.pub",
            "wss://relay.primal.net",
            "wss://purplepag.es",
            "wss://user.kindpag.es",
            "wss://indexer.coracle.social",
            "wss://directory.yabu.me",
            "wss://profiles.nostr1.com"
        )
        
        $Filter = @{
            kinds = @(10002)
            authors = @($hex)
            limit = 1
        }
                
        $Event = Get-NostrEvent -hex $hex -Relays $DefaultRelays -Filter $Filter
        
        $FullRelays = [System.Collections.Generic.HashSet[string]]::new()
        
        foreach($url in $DefaultRelays)
        {
            [void]$FullRelays.Add($url)
        }
        
        if($Event)
        {
            foreach ($tag in $Event.tags) {
                if ($tag.Count -ge 2 -and $tag[0] -eq 'r') {
                    [void]$FullRelays.Add($tag[1])
                }
            }
        }
        
        $Filter = @{
            kinds = @(32195)
            authors = @($hex)
            "#d" = @("contenthash")
            limit = 1
        }
        
        $Event = Get-NostrEvent -hex $hex -Relays $FullRelays -Filter $Filter
        #$listString = $Event | Format-List | Out-String
        #Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show($listString);
        
        return $Event.content
    }
    
    ### (20261215) NDS handler ##########################################################
    function Resolve-NDS {
        param([string]$domain)
        
        $uriBuilder = [System.UriBuilder]$domain
        $npub = [System.IO.Path]::GetFileNameWithoutExtension($uriBuilder.Host)
        $content = $null
        
        if($store.ContainsKey($npub))
        {
            $content = $store[$npub]
        }
        else
        {
        
            $decoded = ConvertFrom-Bech32 -BechString $npub
            $rawBytes = Convert-Bits -Data $decoded.Words -FromBits 5 -ToBits 8 -Pad $false
            $hex = [BitConverter]::ToString($rawBytes) -replace '-', '' 
            
            $raw = Get-ContentHash -hex $hex 
            
            function Test-IsUrl {
                param ([string]$Url)
                
                $uri = $null
                # Check if the string parses as an absolute URI and uses http/https
                return [uri]::TryCreate($Url, [System.UriKind]::Absolute, [ref]$uri) -and 
                       ($uri.Scheme -in @('ipfs', 'ipns'))
            }
            
            if(Test-IsUrl $raw)
            {
                $content = $raw
                $store[$npub] = $content
            }
            else
            {
                $content = "ipfs://null/"
            }
        }
        
        $contentUri = [System.Uri]$content
        $uriBuilder.Scheme = $contentUri.Scheme
        $uriBuilder.Host = $contentUri.Host
        $target = $uriBuilder.Uri.ToString()        
        
        return $target
    }    

    try {
        $request = $Context.Request
        $response = $Context.Response
        
        $RawUrl = $request.RawUrl
        #Add-Type -AssemblyName System.Windows.Forms;[System.Windows.Forms.MessageBox]::Show($RawUrl);
        
        # Detect direct request to listener address
        if($RawUrl.StartsWith("/"))
        {
                if($RawUrl -eq "/pac")
                {
                  $pac = '
                            function FindProxyForURL(url, host) {
                                // Strip port if included in host
                                var cleanHost = host.replace(/:\d+$/, "");

                                // Bypass localhost and plain hostnames
                                if (isPlainHostName(cleanHost) || cleanHost === "localhost") {
                                    return "DIRECT";
                                }

                                // Bypass all IPv4 addresses (e.g., 127.0.0.1, 192.168.1.1, 8.8.8.8)
                                var ipv4Regex = /^(\d{1,3}\.){3}\d{1,3}$/;
                                if (ipv4Regex.test(cleanHost)) {
                                    return "DIRECT";
                                }

                                // Bypass all IPv6 addresses (usually enclosed in brackets like [::1])
                                if (cleanHost.indexOf(":") !== -1) {
                                    return "DIRECT";
                                }

                                // Route all other domain names to your local proxy/server
                                return "PROXY 127.0.0.1:'+$hash.Port+'";
                            }
                  '
                  $response.StatusCode = 200
                  $buffer = [Text.Encoding]::UTF8.GetBytes($pac)
                  $response.ContentType = "text/plain"
                  $response.OutputStream.Write($buffer,0,$buffer.Length)
                  $response.OutputStream.Close()
                  return
                }
                else
                {
                  $response.StatusCode = 200
                  $buffer = [Text.Encoding]::UTF8.GetBytes("Dwebplorer")
                  $response.ContentType = "text/html; charset=utf-8"
                  $response.OutputStream.Write($buffer,0,$buffer.Length)
                  $response.OutputStream.Close()
                  return
                }
        }        
       
        $uriBuilder = [System.UriBuilder]$RawUrl
        $domain = $uriBuilder.Host
        
        # Detect request GET to localhost, need upgrade to support other method
        if($domain -eq "127.0.0.1" -or $domain -eq "localhost")
        {
              $handler = New-Object System.Net.Http.HttpClientHandler
              $client = New-Object System.Net.Http.HttpClient($handler)

              $result = $client.GetAsync($RawUrl).Result
              $bytes = $result.Content.ReadAsByteArrayAsync().Result

              $response.StatusCode = [int]$result.StatusCode
              $response.ContentType = $result.Content.Headers.ContentType.ToString()
              $response.ContentLength64 = $bytes.Length

              $response.OutputStream.Write($bytes,0,$bytes.Length)
              $response.OutputStream.Close()

              $client.Dispose()
              return        
        }
        
        #Reversve target url
        $targetMark = [System.IO.Path]::GetExtension($domain)
        $targetName = $null
        $targetExt = $null
        $targetUrl = $null
        if($targetMark -eq ".localhost"){
            $truedomain = [System.IO.Path]::GetFileNameWithoutExtension($domain)
            $targetName = [System.IO.Path]::GetFileNameWithoutExtension($truedomain)
            $targetExt = [System.IO.Path]::GetExtension($truedomain)
            $targetExt = $targetExt -replace '^.',''
            $uriBuilder.Scheme = $targetExt
            $uriBuilder.Host = $targetName
            $uriBuilder.Port = -1
            $targetUrl = $uriBuilder.Uri.ToString()            
        }else{
            $targetUrl = $RawUrl
        }

        Write-Host "[$(Get-Date)] $targetUrl"
        
        if ($targetExt -eq "ipfs" -or $targetExt -eq "ipns")
        {       
            $currentUri = [System.Uri]$targetUrl
            $currentExt = [System.IO.Path]::GetExtension($currentUri.Host)
            
            if($currentExt -eq ".nostr")
            {
                # resolve NDS domain
                $targetUrl = Resolve-NDS -domain $targetUrl
                
            }
            
            $RawUrl = $null
            if($hash.KuboGateway)
            {
                # use ipfs kubo path gateway, problem with asset location
                <#$target = $targetUrl -replace '://','/'
                $gateway = $hash.KuboGateway+"/"
                $RawUrl = $gateway+$target
                $res = Invoke-WebRequest -Uri $RawUrl -UseBasicParsing
                $response.StatusCode = [int]$res.StatusCode
                $response.ContentType = $res.Headers['Content-Type'] | Select-Object -First 1
                $response.ContentLength64 = $res.RawContentStream.Length
                $res.RawContentStream.Position = 0
                $res.RawContentStream.CopyTo($response.OutputStream)
                $response.OutputStream.Close()#>
                
                # use ipfs kubo subdomain gateway
                if ($PSVersionTable.PSEdition -eq 'Desktop') {
                    # PowerShell 5.1 (.NET Framework)
                    # Powershell 5.1 not support request localhost subdomain need hack
                    $targetBuilder = [System.UriBuilder]$targetUrl
                    $gatewayUri = [System.Uri]$hash.KuboGateway
                    $targetHost = $targetBuilder.Host+"."+$targetBuilder.Scheme+".localhost"
                    $targetBuilder.Host = $gatewayUri.Host
                    $targetBuilder.Scheme = "http"
                    $targetBuilder.Port = $gatewayUri.Port
                    $RawUrl = $targetBuilder.Uri.ToString()
                    $headers = @{
                        "Host" = $targetHost+":"+$gatewayUri.Port
                    }
                    $res = Invoke-WebRequest -Uri $RawUrl -Headers $headers -UseBasicParsing
                    $response.StatusCode = [int]$res.StatusCode
                    $response.ContentType = $res.Headers['Content-Type'] | Select-Object -First 1
                    $response.ContentLength64 = $res.RawContentStream.Length
                    $res.RawContentStream.Position = 0
                    $res.RawContentStream.CopyTo($response.OutputStream)
                    $response.OutputStream.Close()
                }
                elseif ($PSVersionTable.PSEdition -eq 'Core') {
                    # PowerShell 7+ (.NET Core / .NET 8+)
                    # Powershell 7+ support request localhost subdomain
                    $targetBuilder = [System.UriBuilder]$targetUrl
                    $gatewayUri = [System.Uri]$hash.KuboGateway
                    $targetHost = $targetBuilder.Host+"."+$targetBuilder.Scheme+".localhost"
                    $targetBuilder.Scheme = "http"
                    $targetBuilder.Host = $targetHost
                    $targetBuilder.Port = $gatewayUri.Port
                    $RawUrl = $targetBuilder.Uri.ToString()
                    $res = Invoke-WebRequest -Uri $RawUrl -UseBasicParsing
                    $response.StatusCode = [int]$res.StatusCode
                    $response.ContentType = $res.Headers['Content-Type'] | Select-Object -First 1
                    $response.ContentLength64 = $res.RawContentStream.Length
                    $res.RawContentStream.Position = 0
                    $res.RawContentStream.CopyTo($response.OutputStream)
                    $response.OutputStream.Close()
                }     
            }
            else
            {
                # fallback to publick gateway
                $target = $targetUrl -replace '://','/'
                $gateway = "https://ipfs.filebase.io/"
                $RawUrl = $gateway+$target
                $res = Invoke-WebRequest -Uri $RawUrl -UseBasicParsing
                $response.StatusCode = [int]$res.StatusCode
                $response.ContentType = $res.Headers['Content-Type'] | Select-Object -First 1
                $response.ContentLength64 = $res.RawContentStream.Length
                $res.RawContentStream.Position = 0
                $res.RawContentStream.CopyTo($response.OutputStream)
                $response.OutputStream.Close()
            }       
            return                        
        }
        elseif ($targetExt -eq "ipfs1" -or $targetExt -eq "ipns1")
        {       
            $target = $targetUrl -replace '://','/'
            $RawUrl = "https://ipfs.filebase.io/"+$target
            $res = Invoke-WebRequest -Uri $RawUrl -UseBasicParsing
            $response.StatusCode = [int]$res.StatusCode
            $response.ContentType = $res.Headers['Content-Type'] | Select-Object -First 1
            $response.ContentLength64 = $res.RawContentStream.Length
            $res.RawContentStream.Position = 0
            $res.RawContentStream.CopyTo($response.OutputStream)
            $response.OutputStream.Close()
            $client.Dispose()
            
            # alternative
            <#$handler = New-Object System.Net.Http.HttpClientHandler
            $client = New-Object System.Net.Http.HttpClient($handler)
            $result = $client.GetAsync($RawUrl).Result
            $bytes = $result.Content.ReadAsByteArrayAsync().Result
            $response.StatusCode = [int]$result.StatusCode
            $response.ContentType = $result.Content.Headers.ContentType.ToString()
            $response.ContentLength64 = $bytes.Length
            $response.OutputStream.Write($bytes,0,$bytes.Length)
            $response.OutputStream.Close()
            $client.Dispose()#>            
            
            return                        
        }        
        elseif ($targetExt -eq "server")
        {
            if ($targetName -eq "welcome")
            {
              $response.StatusCode = 200
              $buffer = [Text.Encoding]::UTF8.GetBytes("Welcome")
              $response.ContentType = "text/html; charset=utf-8"
              $response.OutputStream.Write($buffer,0,$buffer.Length)
              $response.OutputStream.Close() 
              return            
            }
            elseif ($targetName -eq "github")
            {
              Start-Process "https://nuzulul.github.io/Dwebplorer/";
              $response.StatusCode = 200
              $buffer = [Text.Encoding]::UTF8.GetBytes("Welcome")
              $response.ContentType = "text/html; charset=utf-8"
              $response.OutputStream.Write($buffer,0,$buffer.Length)
              $response.OutputStream.Close() 
              return            
            }
            elseif ($targetName -eq "exit")
            {
              $hash.Form.Close()
              $hash.Shutdown = $true

              $response.StatusCode = 200
              $buffer = [Text.Encoding]::UTF8.GetBytes("Exit")
              $response.OutputStream.Write($buffer,0,$buffer.Length)                
              $response.OutputStream.Close()  
              return                           
            }
            elseif ($targetName -eq "message")
            {
              $hash.Message = $RawUrl
              $hash.Form.TopMost = $true
              $hash.Form.Activate()
              $hash.Form.Focus()
              $hash.Form.WindowState = [System.Windows.Forms.FormWindowState]::Minimized
              $hash.Form.WindowState = [System.Windows.Forms.FormWindowState]::Normal
              $hash.Form.TopMost = $false
              return
            }              
            else
            {             
              $response.StatusCode = 400
              $buffer = [Text.Encoding]::UTF8.GetBytes("Invalid URL")
              $response.OutputStream.Write($buffer,0,$buffer.Length)
              $response.OutputStream.Close()
              return
            }
        }        
        else
        {
            #$response.StatusCode = [int][System.Net.HttpStatusCode]::NotFound # 404
            $response.StatusCode = 502
            $response.Close()
            return
        }        
        
    }
    catch {
        $response = $Context.Response
        $response.StatusCode = 500
        $buffer = [Text.Encoding]::UTF8.GetBytes($_.Exception.Message)
        $response.OutputStream.Write($buffer,0,$buffer.Length)
        $response.Close()
        return        
    }
    finally {
        # Always close the output stream to complete the HTTP response
        $Context.Response.OutputStream.Close()
    }
    
    if($hash.Log)
    {
      Stop-Transcript
    }
    
}

#########################################################################################
### (20261207) Main Loop
#########################################################################################
try {
    # Start the first async listen task
    $contextTask = $listener.GetContextAsync()

    while ($listener.IsListening) {
        # Wait briefly so Ctrl+C remains responsive in the console
        if ($contextTask.Wait(200)) {
            $context = $contextTask.Result
            
            # Immediately queue the next async listener before processing
            $contextTask = $listener.GetContextAsync()

            # Dispatch the request to the RunspacePool
            $ps = [powershell]::Create().AddScript($requestHandler).AddArgument($hash).AddArgument($store).AddArgument($context)
            $ps.RunspacePool = $runspacePool

            $jobs.Add(@{
                Pipe   = $ps
                Handle = $ps.BeginInvoke()
            })
        }

        # Clean up completed background runspaces to prevent memory leaks
        for ($i = $jobs.Count - 1; $i -ge 0; $i--) {
            if ($jobs[$i].Handle.IsCompleted) {
                $jobs[$i].Pipe.EndInvoke($jobs[$i].Handle)
                $jobs[$i].Pipe.Dispose()
                $jobs.RemoveAt($i)
            }
        }
        
        if($hash.Shutdown)
        {
            $hash.Shutdown = $false
            break
        }
    }
}
finally {
    Write-Host "Shutting down listener..."
    $listener.Stop()
    $listener.Close()
    $runspacePool.Close()
    $runspacePool.Dispose()
}

#Force close this powershell
Get-Process powershell, pwsh -ErrorAction SilentlyContinue | Where-Object { $_.Id -eq $PID } | Stop-Process -Force