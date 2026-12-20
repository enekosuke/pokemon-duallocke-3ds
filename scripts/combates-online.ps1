# ==============================================================================
#  Combates online de UltraSol Nexus (Azahar) - crear sala / unirse con un codigo
#  Ventana sencilla: el anfitrion pulsa "Crear sala", comparte el codigo, y los demas
#  lo pegan y pulsan "Unirme". El programa pone tu nombre en la consola 3DS, abre el
#  juego y entra en la sala solo (automatizando el dialogo "Conectar directamente").
#  No necesita VPN. Para jugar desde fuera de casa el anfitrion necesita una direccion
#  publica: un tunel (p. ej. playit.gg) o el puerto UDP 24872 abierto en el router.
#
#  Uso:  combates-online.ps1                 -> abre la ventana
#        -Snapshot ruta.png                  -> guarda una captura de la ventana y sale (pruebas)
#        -Auto host|join [-AutoCode codigo]  -> hace el flujo sin pulsar nada (pruebas)
# ==============================================================================
param([string]$Snapshot, [string]$Auto, [string]$AutoCode, [string]$ResultFile, [string]$AzaharExe, [string]$Rom, [switch]$KeepOpen)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, UIAutomationClient, UIAutomationTypes, System.Windows.Forms
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$CfgDir  = Join-Path $env:APPDATA "UltraSolCombates"
$CfgFile = Join-Path $CfgDir "config.json"
$TitleId = "00040000001B5000"
$Port    = 24872
$script:RoomProc = $null
$script:Busy = $false

# ----------------------------------------------------------------- configuracion
function Load-Cfg {
    $c = [ordered]@{ azahar = ""; rom = ""; name = ""; tunnel = "" }
    if (Test-Path $CfgFile) { try { $j = Get-Content $CfgFile -Raw -Encoding UTF8 | ConvertFrom-Json; foreach ($k in @($c.Keys)) { if ($j.$k) { $c[$k] = [string]$j.$k } } } catch {} }
    return $c
}
function Save-Cfg { New-Item -ItemType Directory -Force $CfgDir | Out-Null; ($script:Cfg | ConvertTo-Json) | Set-Content $CfgFile -Encoding UTF8 }
$script:Cfg = Load-Cfg
if ($AzaharExe) { $script:Cfg.azahar = $AzaharExe }
if ($Rom) { $script:Cfg.rom = $Rom }

function Find-Azahar {
    if ($script:Cfg.azahar -and (Test-Path -LiteralPath $script:Cfg.azahar)) { return $script:Cfg.azahar }
    $run = Get-Process azahar -ErrorAction SilentlyContinue | Where-Object { $_.Path } | Select-Object -First 1
    if ($run) { return $run.Path }
    $cand = @((Join-Path $ScriptDir "..\tools\azahar\azahar.exe"))
    foreach ($c in $cand) { if (Test-Path -LiteralPath $c) { return (Resolve-Path -LiteralPath $c).Path } }
    foreach ($root in @("$env:USERPROFILE\Downloads", "$env:USERPROFILE\Desktop", "$env:USERPROFILE\Documents", "$env:LOCALAPPDATA\Programs", "C:\Program Files")) {
        if (-not (Test-Path $root)) { continue }
        $f = Get-ChildItem $root -Recurse -Depth 3 -Filter azahar.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($f) { return $f.FullName }
    }
    return ""
}
function Find-Rom {
    if ($script:Cfg.rom -and (Test-Path -LiteralPath $script:Cfg.rom)) { return $script:Cfg.rom }
    $roots = @((Join-Path $ScriptDir "..\juegos"), "$env:USERPROFILE\Downloads", "$env:USERPROFILE\Desktop", "$env:USERPROFILE\Documents")
    foreach ($root in $roots) {
        if (-not (Test-Path $root)) { continue }
        $f = Get-ChildItem $root -Recurse -Depth 3 -Filter *.3ds -ErrorAction SilentlyContinue | Where-Object { $_.Length -eq 8589934592 -or $_.Name -match 'UltraSol|Ultra ?Sun' } | Select-Object -First 1
        if ($f) { return $f.FullName }
    }
    return ""
}
function Get-UserDir {
    $dir = Split-Path -Parent $script:Cfg.azahar
    $p = Join-Path $dir "user"
    if (Test-Path $p) { return $p }
    return (Join-Path $env:APPDATA "Azahar")
}

# ----------------------------------------------------------------- nombre de la consola 3DS
function Set-ConsoleName([string]$name) {
    $f = Join-Path (Get-UserDir) "nand\data\00000000000000000000000000000000\sysdata\00010017\00000000\config"
    if (-not (Test-Path -LiteralPath $f)) { return "no existe aun (abre Azahar una vez)" }
    $d = [IO.File]::ReadAllBytes($f)
    $n = [BitConverter]::ToUInt16($d, 0)
    for ($i = 0; $i -lt $n; $i++) {
        $p = 4 + $i * 12
        $id = [BitConverter]::ToUInt32($d, $p)
        if ($id -ne 0x000A0000) { continue }
        $off = [BitConverter]::ToUInt32($d, $p + 4)
        $cur = [Text.Encoding]::Unicode.GetString($d, $off, 0x1C).Split([char]0)[0]
        if ($cur -ceq $name) { return "ya estaba" }
        $bak = $f + ".antes-de-combates"
        if (-not (Test-Path $bak)) { Copy-Item -LiteralPath $f $bak }
        $nb = [Text.Encoding]::Unicode.GetBytes($name)
        [Array]::Clear($d, $off, 0x1C); [Array]::Copy($nb, 0, $d, $off, $nb.Length)
        [IO.File]::WriteAllBytes($f, $d)
        return "cambiado de '$cur' a '$name'"
    }
    return "bloque de nombre no encontrado"
}

function Set-ConsoleId {
    $f = Join-Path (Get-UserDir) "nand\data\00000000000000000000000000000000\sysdata\00010017\00000000\config"
    if (-not (Test-Path -LiteralPath $f)) { return $false }
    $d = [IO.File]::ReadAllBytes($f); $n = [BitConverter]::ToUInt16($d, 0)
    $new = New-Object byte[] 8; (New-Object Random).NextBytes($new); $new[3] = 0x03; $new[2] = 0x00
    $done = $false
    for ($i = 0; $i -lt $n; $i++) {
        $p = 4 + $i * 12; $id = [BitConverter]::ToUInt32($d, $p)
        if ($id -ne 0x00090000 -and $id -ne 0x00090001) { continue }
        $sz = [BitConverter]::ToUInt16($d, $p + 8)
        $off = if ($sz -gt 4) { [BitConverter]::ToUInt32($d, $p + 4) } else { $p + 4 }
        [Array]::Copy($new, 0, $d, $off, 8); $done = $true
    }
    if ($done) {
        $bak = $f + ".antes-de-combates"; if (-not (Test-Path $bak)) { Copy-Item -LiteralPath $f $bak }
        [IO.File]::WriteAllBytes($f, $d)
    }
    return $done
}

# ----------------------------------------------------------------- codigos
function New-RoomCode([string]$host_, [int]$port, [string]$pass) {
    $raw = "$host_`:$port|$pass"
    $b = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($raw)).Replace('+', '-').Replace('/', '_').TrimEnd('=')
    return "USN1-$b"
}
function Read-RoomCode([string]$text) {
    $t = ($text -replace '\s', '')
    if (-not $t) { return $null }
    $raw = $t
    if ($t -match '^USN1-(.+)$') {
        $b = $Matches[1].Replace('-', '+').Replace('_', '/')
        while ($b.Length % 4) { $b += '=' }
        try { $raw = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b)) } catch { return $null }
    }
    $pass = ""
    if ($raw -match '^([^|]*)\|(.*)$') { $raw = $Matches[1]; $pass = $Matches[2] }
    if ($raw -match '^(.+):(\d{2,5})$') { return @{ host = $Matches[1]; port = [int]$Matches[2]; pass = $pass } }
    return $null
}

# ----------------------------------------------------------------- red
function Get-LanIp {
    $r = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1
    if ($r) { $ip = Get-NetIPAddress -InterfaceIndex $r.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1; if ($ip) { return $ip.IPAddress } }
    return ""
}
function Get-PublicIp {
    try { return (Invoke-RestMethod -Uri "https://api.ipify.org" -TimeoutSec 6).ToString().Trim() } catch { return "" }
}
function Try-Upnp {
    try {
        $nat = New-Object -ComObject HNetCfg.NATUPnP; $m = $nat.StaticPortMappingCollection
        if (-not $m) { return $false }
        [void]$m.Add($Port, "UDP", $Port, (Get-LanIp), $true, "UltraSol Combates"); return $true
    } catch { return $false }
}
function Remove-Upnp { try { $nat = New-Object -ComObject HNetCfg.NATUPnP; $nat.StaticPortMappingCollection.Remove($Port, "UDP") } catch {} }

# ----------------------------------------------------------------- interfaz base
$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Combates UltraSol" Width="560" SizeToContent="Height" WindowStartupLocation="CenterScreen"
        Background="#0F1220" FontFamily="Segoe UI" ResizeMode="CanMinimize">
  <Window.Resources>
    <Style x:Key="Big" TargetType="Button">
      <Setter Property="Foreground" Value="White"/><Setter Property="FontSize" Value="16"/><Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Height" Value="50"/><Setter Property="Cursor" Value="Hand"/><Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="12">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.88"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Small" TargetType="Button" BasedOn="{StaticResource Big}">
      <Setter Property="Height" Value="34"/><Setter Property="FontSize" Value="13"/><Setter Property="Padding" Value="14,0"/>
      <Setter Property="Background" Value="#2A3050"/>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Background" Value="#0F1220"/><Setter Property="Foreground" Value="#E8EAF6"/><Setter Property="CaretBrush" Value="White"/>
      <Setter Property="BorderBrush" Value="#2A3050"/><Setter Property="Padding" Value="10,7"/><Setter Property="FontSize" Value="14"/>
      <Setter Property="SelectionBrush" Value="#3B82F6"/>
    </Style>
    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="#181C2E"/><Setter Property="CornerRadius" Value="16"/><Setter Property="Padding" Value="18"/>
      <Setter Property="Margin" Value="0,0,0,14"/>
    </Style>
  </Window.Resources>
  <StackPanel Margin="22,20,22,18">
    <TextBlock Text="Combates UltraSol" FontSize="26" FontWeight="Bold" Foreground="#E8EAF6"/>
    <TextBlock Text="Crea una sala o únete con un código. Sin VPN." FontSize="13" Foreground="#8D93B8" Margin="0,2,0,14"/>

    <Border Style="{StaticResource Card}">
      <StackPanel>
        <TextBlock Text="TU NOMBRE EN EL JUEGO" FontSize="11" FontWeight="Bold" Foreground="#8D93B8"/>
        <TextBox x:Name="TxtName" MaxLength="10" Margin="0,6,0,0"/>
        <TextBlock Text="Máximo 10 letras. Tiene que ser distinto al de tus amigos." FontSize="11" Foreground="#6B7299" Margin="0,5,0,0"/>
      </StackPanel>
    </Border>

    <Border Style="{StaticResource Card}">
      <StackPanel>
        <TextBlock Text="CREAR SALA" FontSize="11" FontWeight="Bold" Foreground="#22C55E"/>
        <TextBlock Text="Tú haces de anfitrión: se abre la sala y el juego, y te damos un código para tus amigos." FontSize="12.5" Foreground="#B9BEDD" TextWrapping="Wrap" Margin="0,4,0,10"/>
        <CheckBox x:Name="ChkLan" Content="Estamos todos en la misma casa / red" Foreground="#B9BEDD" FontSize="12.5" Margin="0,0,0,8"/>
        <TextBlock Text="Dirección de tu túnel (solo si usas uno, por ejemplo playit.gg)" FontSize="11" Foreground="#6B7299"/>
        <TextBox x:Name="TxtTunnel" Margin="0,4,0,12"/>
        <Button x:Name="BtnHost" Content="Crear sala y abrir el juego" Style="{StaticResource Big}" Background="#16A34A"/>
        <StackPanel x:Name="PanCode" Visibility="Collapsed" Margin="0,12,0,0">
          <TextBlock Text="Pásales este código a tus amigos:" FontSize="12" Foreground="#B9BEDD"/>
          <Grid Margin="0,5,0,0"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <TextBox x:Name="TxtCode" IsReadOnly="True" FontFamily="Consolas" FontSize="13"/>
            <Button x:Name="BtnCopy" Grid.Column="1" Content="Copiar" Style="{StaticResource Small}" Margin="8,0,0,0" Background="#16A34A" MinWidth="76"/></Grid>
        </StackPanel>
        <TextBlock x:Name="LnkHelp" Text="¿Cómo consigo una dirección para que entren desde fuera de casa?" FontSize="11.5" Foreground="#60A5FA" Cursor="Hand" Margin="0,10,0,0"/>
      </StackPanel>
    </Border>

    <Border Style="{StaticResource Card}">
      <StackPanel>
        <TextBlock Text="UNIRME A UNA SALA" FontSize="11" FontWeight="Bold" Foreground="#60A5FA"/>
        <TextBlock Text="Pega el código que te ha pasado tu amigo." FontSize="12.5" Foreground="#B9BEDD" Margin="0,4,0,8"/>
        <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <TextBox x:Name="TxtJoin" FontFamily="Consolas" FontSize="13"/>
          <Button x:Name="BtnPaste" Grid.Column="1" Content="Pegar" Style="{StaticResource Small}" Margin="8,0,0,0" MinWidth="76"/></Grid>
        <Button x:Name="BtnJoin" Content="Unirme y abrir el juego" Style="{StaticResource Big}" Background="#2563EB" Margin="0,12,0,0"/>
      </StackPanel>
    </Border>

    <Border Style="{StaticResource Card}" Padding="14,10">
      <StackPanel>
        <TextBlock x:Name="TxtStatus" Text="Listo." FontSize="13" Foreground="#E8EAF6" TextWrapping="Wrap"/>
        <TextBox x:Name="TxtLog" Height="86" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" FontSize="11" FontFamily="Consolas" Foreground="#8D93B8" Margin="0,8,0,0" Visibility="Collapsed"/>
      </StackPanel>
    </Border>

    <Expander Header="Ajustes (rutas del emulador y del juego)" Foreground="#8D93B8" FontSize="12">
      <StackPanel Margin="0,8,0,0">
        <TextBlock Text="Azahar (azahar.exe)" FontSize="11" Foreground="#6B7299"/>
        <Grid Margin="0,3,0,8"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <TextBox x:Name="TxtAz"/><Button x:Name="BtnAz" Grid.Column="1" Content="Buscar..." Style="{StaticResource Small}" Margin="8,0,0,0" MinWidth="76"/></Grid>
        <TextBlock Text="Juego (.3ds de UltraSol Nexus)" FontSize="11" Foreground="#6B7299"/>
        <Grid Margin="0,3,0,0"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <TextBox x:Name="TxtRom"/><Button x:Name="BtnRom" Grid.Column="1" Content="Buscar..." Style="{StaticResource Small}" Margin="8,0,0,0" MinWidth="76"/></Grid>
      </StackPanel>
    </Expander>
  </StackPanel>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]$xaml)))
$ui = @{}
foreach ($n in 'TxtName','ChkLan','TxtTunnel','BtnHost','PanCode','TxtCode','BtnCopy','LnkHelp','TxtJoin','BtnPaste','BtnJoin','TxtStatus','TxtLog','TxtAz','BtnAz','TxtRom','BtnRom') { $ui[$n] = $win.FindName($n) }

function Pump { $f = New-Object Windows.Threading.DispatcherFrame; [void][Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Background, [Action]{ $f.Continue = $false }); [Windows.Threading.Dispatcher]::PushFrame($f) }
function Wait-Ms([int]$ms) { $t = [Diagnostics.Stopwatch]::StartNew(); while ($t.ElapsedMilliseconds -lt $ms) { Pump; Start-Sleep -Milliseconds 60 } }
function Status([string]$msg, [string]$color = "#E8EAF6") {
    $ui.TxtStatus.Text = $msg; $ui.TxtStatus.Foreground = (New-Object Windows.Media.BrushConverter).ConvertFromString($color)
    $ui.TxtLog.Visibility = 'Visible'; $ui.TxtLog.AppendText(("{0:HH:mm:ss}  {1}`r`n" -f (Get-Date), $msg)); $ui.TxtLog.ScrollToEnd(); Pump
}
function Set-Busy([bool]$b) { $script:Busy = $b; foreach ($k in 'BtnHost','BtnJoin') { $ui[$k].IsEnabled = -not $b }; Pump }

# ----------------------------------------------------------------- UI Automation del emulador
function Get-AzWindow([int]$procId) {
    $root = [Windows.Automation.AutomationElement]::RootElement
    $cond = New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::ProcessIdProperty), $procId
    foreach ($w in $root.FindAll([Windows.Automation.TreeScope]::Children, $cond)) { if ($w.Current.Name -like 'Azahar*' -and $w.Current.Name -notlike '*Secundaria*') { return $w } }
    return $null
}
function Find-ByIdPid([string]$id, [int]$procId) {
    $root = [Windows.Automation.AutomationElement]::RootElement
    $cond = New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::ProcessIdProperty), $procId
    foreach ($w in $root.FindAll([Windows.Automation.TreeScope]::Children, $cond)) {
        if ($w.Current.AutomationId -eq $id) { return $w }
        $f = Find-ById $w $id; if ($f) { return $f }
    }
    return $null
}
function Find-ById($root, [string]$id) {
    $c = New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::AutomationIdProperty), $id
    return $root.FindFirst([Windows.Automation.TreeScope]::Descendants, $c)
}
function Get-MenuItems($root) {
    $all = $root.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
    $res = @(); foreach ($i in $all) { if ($i.Current.ControlType.ProgrammaticName -eq 'ControlType.MenuItem') { $res += $i } }
    return $res
}
function Dismiss-UpdateNag([int]$procId) {
    $root = [Windows.Automation.AutomationElement]::RootElement
    $cond = New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::ProcessIdProperty), $procId
    foreach ($w in $root.FindAll([Windows.Automation.TreeScope]::Children, $cond)) {
        foreach ($e in $w.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)) {
            if ($e.Current.ControlType.ProgrammaticName -eq 'ControlType.Button' -and $e.Current.Name -match '^(Ignorar|Ignore)$') { try { $e.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Wait-Ms 400 } catch {} }
        }
    }
}
function Connect-Room([int]$procId, [string]$hostAddr, [int]$port, [string]$pass) {
    Dismiss-UpdateNag $procId
    $w = Get-AzWindow $procId; if (-not $w) { return "no encuentro la ventana de Azahar" }
    $mp = $null; foreach ($i in (Get-MenuItems $w)) { if ($i.Current.Name -match '^(Multijugador|Multiplayer)$') { $mp = $i; break } }
    if (-not $mp) { return "no encuentro el menu Multijugador" }
    $mp.GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Wait-Ms 700
    $root = [Windows.Automation.AutomationElement]::RootElement
    $dc = $null; foreach ($i in (Get-MenuItems $w)) { if ($i.Current.Name -match 'irectamente|Direct') { $dc = $i; break } }
    if (-not $dc) { return "no encuentro 'Conectar directamente'" }
    $dc.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
    $dlg = $null
    for ($t = 0; $t -lt 25 -and -not $dlg; $t++) { Wait-Ms 300; $dlg = Find-ByIdPid 'QApplication.DirectConnect' $procId }
    if (-not $dlg) { return "no se abre el dialogo de conexion" }
    foreach ($pair in @(@('QApplication.DirectConnect.ip_container.ip', $hostAddr), @('QApplication.DirectConnect.ip_container.port', "$port"), @('QApplication.DirectConnect.password', $pass))) {
        $e = Find-ById $dlg $pair[0]; if ($e) { $e.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue($pair[1]) }
    }
    $btn = Find-ById $dlg 'QApplication.DirectConnect.connect'; if (-not $btn) { return "no encuentro el boton Conectar" }
    $btn.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
    for ($t = 0; $t -lt 40; $t++) {
        Wait-Ms 500
        $room = Find-ByIdPid 'QApplication.ClientRoom' $procId
        if ($room -and $room.Current.Name -match 'conectado|connected') { return "OK" }
        $err = Find-ByIdPid 'QApplication.QMessageBox' $procId
        if ($err) {
            $txt = ""; foreach ($k in $err.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)) { $txt += " " + $k.Current.Name }
            if ($txt -match 'ID de Consola|Console ID') { return "ID" }
            return "el servidor ha rechazado la conexion ($($txt.Trim()))"
        }
        if ($false) { return "el servidor ha rechazado la conexion (comprueba el codigo y que el anfitrion tiene la sala abierta)" }
    }
    return "no se ha podido confirmar la conexion"
}

function Launch-Game {
    $abierto = Get-Process azahar -ErrorAction SilentlyContinue | Where-Object { $_.Path -and ($_.Path -ieq $script:Cfg.azahar) }
    if ($abierto) { throw "Azahar ya está abierto. Guarda tu partida, ciérralo y vuelve a pulsar." }
    if (-not (Test-Path -LiteralPath $script:Cfg.azahar)) { throw "No encuentro azahar.exe. Elígelo en Ajustes." }
    if (-not (Test-Path -LiteralPath $script:Cfg.rom)) { throw "No encuentro el juego (.3ds). Elígelo en Ajustes." }
    if (-not (Test-Path -LiteralPath ($script:Cfg.rom + ".romfs"))) { throw "Falta el archivo '$([IO.Path]::GetFileName($script:Cfg.rom)).romfs' junto al juego. Ejecuta antes el randomizador." }
    $p = Start-Process -FilePath $script:Cfg.azahar -ArgumentList ('"' + $script:Cfg.rom + '"') -WorkingDirectory (Split-Path -Parent $script:Cfg.azahar) -PassThru
    for ($t = 0; $t -lt 120; $t++) {
        Wait-Ms 1000; $p.Refresh()
        if ($p.HasExited) { throw "Azahar se ha cerrado al arrancar. Mira user\log\azahar_log.txt." }
        if ($p.MainWindowTitle -match 'Ultra|Sun|Sol') { Wait-Ms 4000; return $p.Id }
    }
    throw "El juego tarda demasiado en abrirse."
}

function Connect-WithRetry([int]$id, [string]$hostAddr, [int]$port, [string]$pass) {
    $r = Connect-Room $id $hostAddr $port $pass
    if ($r -eq "ID") {
        Status "Tu ID de consola coincide con el de otro jugador. Lo cambio y reabro el juego..." "#F59E0B"
        Get-Process -Id $id -ErrorAction SilentlyContinue | Stop-Process -Force; Wait-Ms 3000
        if (-not (Set-ConsoleId)) { return "no he podido cambiar el ID de consola" }
        $id2 = Launch-Game
        $script:LastPid = $id2
        $r = Connect-Room $id2 $hostAddr $port $pass
        if ($r -eq "ID") { return "tu ID de consola sigue repetido" }
    }
    return $r
}
function Check-Setup {
    $ui.TxtAz.Text = $script:Cfg.azahar; $ui.TxtRom.Text = $script:Cfg.rom
    if (-not $script:Cfg.azahar -or -not (Test-Path -LiteralPath $script:Cfg.azahar)) { return "No encuentro Azahar: elígelo en Ajustes." }
    if (-not $script:Cfg.rom -or -not (Test-Path -LiteralPath $script:Cfg.rom)) { return "No encuentro el juego: elígelo en Ajustes." }
    return ""
}
function Get-NameOrFail {
    $n = $ui.TxtName.Text.Trim()
    if (-not $n) { throw "Escribe tu nombre arriba." }
    $script:Cfg.name = $n; $script:Cfg.tunnel = $ui.TxtTunnel.Text.Trim(); Save-Cfg
    return $n
}

function Do-Host {
    Set-Busy $true
    try {
        $problem = Check-Setup; if ($problem) { throw $problem }
        $name = Get-NameOrFail
        Status "Poniendo tu nombre en la consola 3DS..."; Status ("  nombre: " + (Set-ConsoleName $name)) "#8D93B8"
        $roomExe = Join-Path (Split-Path -Parent $script:Cfg.azahar) "azahar-room.exe"
        if (-not (Test-Path -LiteralPath $roomExe)) { throw "Falta azahar-room.exe junto a azahar.exe." }
        $pass = "{0:D4}" -f (Get-Random -Minimum 0 -Maximum 10000)
        Status "Abriendo la sala..."
        if ($script:RoomProc -and -not $script:RoomProc.HasExited) { $script:RoomProc.Kill() }
        $script:RoomProc = Start-Process -FilePath $roomExe -WindowStyle Hidden -PassThru -ArgumentList @('--room-name', '"Combates UltraSol"', '--port', "$Port", '--max_members', '4', '--password', $pass, '--preferred-app', '"Pokemon Ultra Sun"', '--preferred-app-id', $TitleId)
        Wait-Ms 1500; if ($script:RoomProc.HasExited) { throw "La sala no ha arrancado (¿el puerto $Port está en uso?)." }
        # direccion que verán los demas
        $addr = $ui.TxtTunnel.Text.Trim(); $how = ""
        if ($addr) { $how = "tu túnel" }
        elseif ($ui.ChkLan.IsChecked) { $addr = (Get-LanIp) + ":$Port"; $how = "tu red local" }
        else {
            Status "Buscando tu dirección pública..."
            $ip = Get-PublicIp
            if (-not $ip) { throw "No he podido saber tu dirección pública. Usa un túnel o marca 'misma red'." }
            $up = Try-Upnp; $addr = "$ip`:$Port"; $how = if ($up) { "tu IP pública (puerto abierto solo)" } else { "tu IP pública (¡hay que abrir el puerto UDP $Port en el router!)" }
        }
        $h, $pt = if ($addr -match '^(.+):(\d+)$') { $Matches[1], [int]$Matches[2] } else { $addr, $Port }
        $code = New-RoomCode $h $pt $pass
        $ui.TxtCode.Text = $code; $ui.PanCode.Visibility = 'Visible'
        try { [Windows.Clipboard]::SetText($code) } catch {}
        Status "Sala lista con $how. El código está copiado: pégaselo a tus amigos." "#22C55E"
        $id = Launch-Game
        Status "Entrando en tu propia sala..."
        $r = Connect-WithRetry $id "127.0.0.1" $Port $pass
        if ($r -ne "OK") { throw "No he podido entrar en la sala: $r" }
        Status "¡Estás dentro! En el juego abre la Festi Plaza y retaos. Si tus amigos no entran, mira el '¿Cómo...?' de arriba." "#22C55E"
        return "OK host $how"
    } catch { Status $_.Exception.Message "#F59E0B"; return "ERROR: " + $_.Exception.Message }
    finally { Set-Busy $false }
}

function Do-Join([string]$codeText) {
    Set-Busy $true
    try {
        $problem = Check-Setup; if ($problem) { throw $problem }
        $name = Get-NameOrFail
        $c = Read-RoomCode $codeText
        if (-not $c) { throw "Ese código no es válido. Pídele a tu amigo que te lo vuelva a copiar entero." }
        Status "Poniendo tu nombre en la consola 3DS..."; Status ("  nombre: " + (Set-ConsoleName $name)) "#8D93B8"
        $id = Launch-Game
        Status "Entrando en la sala de $($c.host)..."
        $r = Connect-WithRetry $id $c.host $c.port $c.pass
        if ($r -ne "OK") { throw "No he podido entrar: $r" }
        Status "¡Estás dentro! En el juego abre la Festi Plaza y acepta el reto de tu amigo." "#22C55E"
        return "OK join"
    } catch { Status $_.Exception.Message "#F59E0B"; return "ERROR: " + $_.Exception.Message }
    finally { Set-Busy $false }
}

# ----------------------------------------------------------------- eventos
$ui.BtnHost.Add_Click({ [void](Do-Host) })
$ui.BtnJoin.Add_Click({ [void](Do-Join $ui.TxtJoin.Text) })
$ui.BtnCopy.Add_Click({ try { [Windows.Clipboard]::SetText($ui.TxtCode.Text); Status "Código copiado." "#22C55E" } catch {} })
$ui.BtnPaste.Add_Click({ try { $ui.TxtJoin.Text = [Windows.Clipboard]::GetText().Trim() } catch {} })
$ui.BtnAz.Add_Click({ $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = "Azahar|azahar.exe"; if ($d.ShowDialog()) { $script:Cfg.azahar = $d.FileName; Save-Cfg; $ui.TxtAz.Text = $d.FileName } })
$ui.BtnRom.Add_Click({ $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = "Juego 3DS|*.3ds"; if ($d.ShowDialog()) { $script:Cfg.rom = $d.FileName; Save-Cfg; $ui.TxtRom.Text = $d.FileName } })
$ui.TxtAz.Add_LostFocus({ $script:Cfg.azahar = $ui.TxtAz.Text.Trim(); Save-Cfg })
$ui.TxtRom.Add_LostFocus({ $script:Cfg.rom = $ui.TxtRom.Text.Trim(); Save-Cfg })
$ui.LnkHelp.Add_MouseLeftButtonUp({
    [void][Windows.MessageBox]::Show(@"
Para que tus amigos entren desde otra casa el anfitrión necesita una dirección que llegue a su PC. Dos formas, sin VPN:

A) TÚNEL (recomendado, no hace falta tocar el router)
   1. Crea una cuenta gratis en playit.gg e instala su programa.
   2. Crea un túnel de tipo UDP que apunte a 127.0.0.1 puerto $Port.
   3. Te dará una dirección tipo  algo.joinmc.link:12345  (el nombre puede variar).
   4. Pégala en el recuadro 'Dirección de tu túnel' y pulsa Crear sala.

B) ABRIR EL PUERTO EN EL ROUTER
   Redirige el puerto UDP $Port hacia el PC del anfitrión. Si tu operador usa CG-NAT esto no funciona; usa el túnel.

Si estáis en la misma casa, marca la casilla de la misma red y no hace falta nada más.
"@, "Cómo conseguir una dirección", 'OK', 'Information')
})
$win.Add_Closing({
    if ($script:RoomProc -and -not $script:RoomProc.HasExited) { try { $script:RoomProc.Kill() } catch {} }
    Remove-Upnp
})

# ----------------------------------------------------------------- arranque
$script:Cfg.azahar = Find-Azahar
$script:Cfg.rom = Find-Rom
$ui.TxtName.Text = $script:Cfg.name; $ui.TxtTunnel.Text = $script:Cfg.tunnel
$setup = Check-Setup
if ($setup) { Status $setup "#F59E0B" } else { Save-Cfg }

if ($Snapshot) {
    $win.Show(); Wait-Ms 600
    $c = $win.Content; $c.Measure([Windows.Size]::new($win.ActualWidth, 2000)); $c.Arrange([Windows.Rect]::new(0, 0, $win.ActualWidth, $c.DesiredSize.Height))
    $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$win.ActualWidth), ([int]$win.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
    $bmp.Render($win)
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $fs = [IO.File]::Create($Snapshot); $enc.Save($fs); $fs.Close(); $win.Close(); exit 0
}
if ($Auto) {
    $ui.ChkLan.IsChecked = $true
    $win.Add_ContentRendered({
        $res = if ($Auto -eq 'host') { Do-Host } else { Do-Join $AutoCode }
        if ($ResultFile) { Set-Content -Path $ResultFile -Value ("$res`r`ncodigo=" + $ui.TxtCode.Text) -Encoding UTF8 }
        if (-not $KeepOpen) { $win.Close() }
    })
}
[void]$win.ShowDialog()
