# Selector de RAM para Minecraft Java en Windows
# -Instalar : copia este script y crea un acceso directo en el escritorio
# -SoloFunciones : carga las funciones sin abrir la ventana (para pruebas)
param([switch]$Instalar, [switch]$SoloFunciones)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function Show-Aviso($texto) {
    [void][System.Windows.Forms.MessageBox]::Show($texto, 'Selector de RAM')
}

function Install-Selector {
    $destino = Join-Path $env:APPDATA '.minecraft\selector-ram'
    if (-not (Test-Path (Join-Path $env:APPDATA '.minecraft'))) { throw 'No encontre la carpeta .minecraft. Abri Minecraft una vez y proba de nuevo.' }
    New-Item -ItemType Directory -Force $destino -ErrorAction Stop | Out-Null
    $script = Join-Path $destino 'selector-ram.ps1'
    Copy-Item -LiteralPath $PSCommandPath -Destination $script -Force -ErrorAction Stop
    $acceso = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Minecraft - elegir RAM.lnk'
    $atajo = (New-Object -ComObject WScript.Shell).CreateShortcut($acceso)
    $atajo.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $atajo.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
    $atajo.Save()
}

function Set-RamEnArchivo([string]$archivo, [string]$clave, [int]$gb) {
    $datos = Get-Content -LiteralPath $archivo -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
    $p = $datos.profiles.$clave
    if ($null -eq $p) { throw 'No encontre ese perfil.' }
    Copy-Item -LiteralPath $archivo -Destination "$archivo.bak-selector" -Force -ErrorAction Stop
    # Conserva los demas argumentos y cambia solo la memoria
    $otros = @("$($p.javaArgs)" -split '\s+' | Where-Object { $_ -and $_ -notmatch '^-Xm[sx]' })
    $p | Add-Member -NotePropertyName javaArgs -NotePropertyValue ((@("-Xmx$($gb)G") + $otros) -join ' ') -Force
    [IO.File]::WriteAllText($archivo, ($datos | ConvertTo-Json -Depth 32), (New-Object Text.UTF8Encoding($false)))
}

function Get-Perfiles([string]$archivo) {
    $datos = Get-Content -LiteralPath $archivo -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
    $datos.profiles.PSObject.Properties | Sort-Object { "$($_.Value.lastUsed)" } -Descending | ForEach-Object {
        $nombre = $_.Value.name
        if (-not $nombre) { $nombre = $_.Value.lastVersionId }
        [pscustomobject]@{ Clave = $_.Name; Nombre = "$nombre  ($($_.Value.lastVersionId))" }
    }
}

if ($SoloFunciones) { return }

if ($Instalar) {
    try { Install-Selector; Show-Aviso 'Listo. En tu escritorio quedo "Minecraft - elegir RAM".' }
    catch { Show-Aviso "No se pudo instalar: $($_.Exception.Message)" }
    return
}

$archivo = Join-Path $env:APPDATA '.minecraft\launcher_profiles.json'
try { $perfiles = @(Get-Perfiles $archivo) }
catch { Show-Aviso 'No pude leer los perfiles. Abri el launcher de Minecraft una vez y proba de nuevo.'; return }

$ventana = New-Object System.Windows.Forms.Form
$ventana.Text = 'Selector de RAM'
$ventana.ClientSize = New-Object System.Drawing.Size(435, 145)
$ventana.StartPosition = 'CenterScreen'
$ventana.FormBorderStyle = 'FixedDialog'
$ventana.MaximizeBox = $false

$lista = New-Object System.Windows.Forms.ComboBox
$lista.DropDownStyle = 'DropDownList'
$lista.Location = New-Object System.Drawing.Point(15, 15)
$lista.Width = 405
foreach ($pf in $perfiles) { [void]$lista.Items.Add($pf.Nombre) }
if ($perfiles.Count) { $lista.SelectedIndex = 0 }
$ventana.Controls.Add($lista)

$titulo = New-Object System.Windows.Forms.Label
$titulo.Text = 'Cuanta RAM queres usar?'
$titulo.AutoSize = $true
$titulo.Location = New-Object System.Drawing.Point(15, 50)
$ventana.Controls.Add($titulo)

$ramPc = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
$x = 15
foreach ($gb in 4, 6, 8, 16) {
    $boton = New-Object System.Windows.Forms.Button
    $boton.Text = if ($gb -eq 4) { '4 GB (normal)' } else { "$gb GB" }
    $boton.Tag = $gb
    $boton.Size = New-Object System.Drawing.Size(90, 50)
    $boton.Location = New-Object System.Drawing.Point($x, 75)
    # Deja al menos 2 GB libres para Windows
    $boton.Enabled = $gb -le ($ramPc - 2)
    $boton.Add_Click({
        param($origen)
        if ($lista.SelectedIndex -lt 0) { return }
        if (Get-Process -Name Minecraft, MinecraftLauncher, javaw -ErrorAction SilentlyContinue) {
            Show-Aviso 'Primero cerra Minecraft y el launcher (tambien el icono al lado del reloj).'
            return
        }
        try {
            Set-RamEnArchivo $archivo $perfiles[$lista.SelectedIndex].Clave $origen.Tag
            $app = Get-StartApps | Where-Object Name -eq 'Minecraft Launcher' | Select-Object -First 1
            if ($app) { Start-Process "shell:AppsFolder\$($app.AppID)" }
            else { Show-Aviso 'RAM guardada. Ahora abri el launcher.' }
            $ventana.Close()
        } catch { Show-Aviso "No se pudo: $($_.Exception.Message)" }
    })
    $ventana.Controls.Add($boton)
    $x += 105
}

[void]$ventana.ShowDialog()
