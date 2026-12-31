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

function Reset-RamEnArchivo([string]$archivo, [string]$clave) {
    $datos = Get-Content -LiteralPath $archivo -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
    $p = $datos.profiles.$clave
    if ($null -eq $p) { throw 'No encontre ese perfil.' }
    Copy-Item -LiteralPath $archivo -Destination "$archivo.bak-selector" -Force -ErrorAction Stop
    # Quita solo la memoria; si no queda nada, el launcher usa sus valores normales
    $otros = @("$($p.javaArgs)" -split '\s+' | Where-Object { $_ -and $_ -notmatch '^-Xm[sx]' })
    if ($otros.Count) { $p | Add-Member -NotePropertyName javaArgs -NotePropertyValue ($otros -join ' ') -Force }
    else { $p.PSObject.Properties.Remove('javaArgs') }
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

$memoria = Join-Path $env:APPDATA '.minecraft\selector-ram\ultima.txt'
$ultimaGb = 0
$ultimoPerfil = ''
if (Test-Path -LiteralPath $memoria) {
    $guardado = @(Get-Content -LiteralPath $memoria)
    if ($guardado.Count -ge 2) { [void][int]::TryParse($guardado[0], [ref]$ultimaGb); $ultimoPerfil = $guardado[1] }
}

$ramPc = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
$recomendada = if ($ramPc -le 4) { 2 } elseif ($ramPc -le 8) { 4 } else { 6 }

# Colores propios inspirados en bloques de tierra y pasto
$fondo = [System.Drawing.Color]::FromArgb(45, 34, 26)
$verde = [System.Drawing.Color]::FromArgb(70, 140, 50)
$gris = [System.Drawing.Color]::FromArgb(95, 90, 85)
$amarillo = [System.Drawing.Color]::FromArgb(255, 220, 90)

$ventana = New-Object System.Windows.Forms.Form
$ventana.Text = 'Selector de RAM'
$ventana.ClientSize = New-Object System.Drawing.Size(540, 245)
$ventana.StartPosition = 'CenterScreen'
$ventana.FormBorderStyle = 'FixedDialog'
$ventana.MaximizeBox = $false
$ventana.BackColor = $fondo
$ventana.ForeColor = [System.Drawing.Color]::White
$ventana.Font = New-Object System.Drawing.Font('Consolas', 10)

$pasto = New-Object System.Windows.Forms.Panel
$pasto.Dock = 'Top'
$pasto.Height = 8
$pasto.BackColor = $verde
$ventana.Controls.Add($pasto)

$lista = New-Object System.Windows.Forms.ComboBox
$lista.DropDownStyle = 'DropDownList'
$lista.Location = New-Object System.Drawing.Point(15, 20)
$lista.Width = 510
foreach ($pf in $perfiles) { [void]$lista.Items.Add($pf.Nombre) }
if ($perfiles.Count) { $lista.SelectedIndex = 0 }
for ($i = 0; $i -lt $perfiles.Count; $i++) { if ($perfiles[$i].Clave -eq $ultimoPerfil) { $lista.SelectedIndex = $i } }
$ventana.Controls.Add($lista)

$titulo = New-Object System.Windows.Forms.Label
$titulo.Text = "Tu PC tiene $ramPc GB de RAM. Recomendado: $recomendada GB"
$titulo.AutoSize = $true
$titulo.Location = New-Object System.Drawing.Point(15, 60)
$ventana.Controls.Add($titulo)

$x = 15
foreach ($gb in 2, 4, 6, 8, 16) {
    $boton = New-Object System.Windows.Forms.Button
    $boton.Text = "$gb GB"
    $boton.Tag = $gb
    $boton.Size = New-Object System.Drawing.Size(94, 60)
    $boton.Location = New-Object System.Drawing.Point($x, 95)
    $boton.FlatStyle = 'Flat'
    $boton.FlatAppearance.BorderSize = 3
    $boton.FlatAppearance.BorderColor = [System.Drawing.Color]::Black
    # Deja al menos 2 GB libres para Windows
    $boton.Enabled = $gb -le ($ramPc - 2)
    $boton.BackColor = if ($boton.Enabled) { $verde } else { $gris }
    if ($gb -eq $ultimaGb -and $boton.Enabled) { $boton.FlatAppearance.BorderColor = $amarillo }
    $boton.Add_Click({
        param($origen)
        if ($lista.SelectedIndex -lt 0) { return }
        if (Get-Process -Name Minecraft, MinecraftLauncher, javaw -ErrorAction SilentlyContinue) {
            Show-Aviso 'Primero cerra Minecraft y el launcher (tambien el icono al lado del reloj).'
            return
        }
        try {
            $clave = $perfiles[$lista.SelectedIndex].Clave
            Set-RamEnArchivo $archivo $clave $origen.Tag
            New-Item -ItemType Directory -Force (Split-Path $memoria) | Out-Null
            Set-Content -LiteralPath $memoria -Value @("$($origen.Tag)", $clave)
            $app = Get-StartApps | Where-Object Name -eq 'Minecraft Launcher' | Select-Object -First 1
            if ($app) { Start-Process "shell:AppsFolder\$($app.AppID)" }
            else { Show-Aviso 'RAM guardada. Ahora abri el launcher.' }
            $ventana.Close()
        } catch { Show-Aviso "No se pudo: $($_.Exception.Message)" }
    })
    $ventana.Controls.Add($boton)
    $x += 104
}

$pie = New-Object System.Windows.Forms.Label
$pie.Text = 'El borde amarillo marca tu ultima eleccion.'
$pie.AutoSize = $true
$pie.Location = New-Object System.Drawing.Point(15, 170)
$ventana.Controls.Add($pie)

$normal = New-Object System.Windows.Forms.Button
$normal.Text = 'Volver a lo normal'
$normal.Size = New-Object System.Drawing.Size(510, 36)
$normal.Location = New-Object System.Drawing.Point(15, 198)
$normal.FlatStyle = 'Flat'
$normal.BackColor = $gris
$normal.Add_Click({
    if ($lista.SelectedIndex -lt 0) { return }
    if (Get-Process -Name Minecraft, MinecraftLauncher, javaw -ErrorAction SilentlyContinue) {
        Show-Aviso 'Primero cerra Minecraft y el launcher (tambien el icono al lado del reloj).'
        return
    }
    try {
        Reset-RamEnArchivo $archivo $perfiles[$lista.SelectedIndex].Clave
        Remove-Item -LiteralPath $memoria -ErrorAction SilentlyContinue
        Show-Aviso 'Listo: ese perfil volvio a la RAM normal del launcher.'
        $ventana.Close()
    } catch { Show-Aviso "No se pudo: $($_.Exception.Message)" }
})
$ventana.Controls.Add($normal)

[void]$ventana.ShowDialog()
