<#
 SMART HOME SECURITY LAB - importa o laboratorio em outra maquina Windows com Hyper-V.

 Modo facil: de duplo clique em IMPORTAR-LABORATORIO.bat (mesma pasta deste arquivo).
 O script:
   - pede permissao de administrador sozinho;
   - ativa o Hyper-V se ainda nao estiver (pode pedir reiniciar; depois rode de novo);
   - PROCURA sozinho as VMs exportadas (pastas SRV-IOT-UBUNTU, SRV-PRINCIPAL, KALI-AUDITORIA)
     ou os arquivos .7z delas, em todos os discos;
   - escolhe o disco com mais espaco livre para guardar as VMs;
   - cria a rede REDE_DOMESTICA (10.50.0.1/24 + NAT), importa as VMs e liga tudo.

 Uso manual (opcional):
   .\99-importar-laboratorio.ps1 -ExportPath D:\EXPORTADO -Destino D:\HyperV\LAB
#>
param(
    [string]$ExportPath = "",
    [string]$Destino = "",
    [switch]$SemIniciar
)

$ErrorActionPreference = "Stop"

# ---------- auto-elevacao ----------
$ehAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $ehAdmin) {
    $args2 = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($ExportPath) { $args2 += " -ExportPath `"$ExportPath`"" }
    if ($Destino)    { $args2 += " -Destino `"$Destino`"" }
    if ($SemIniciar) { $args2 += " -SemIniciar" }
    Start-Process -FilePath "powershell.exe" -Verb RunAs -ArgumentList $args2
    exit
}

$SwitchNome = "REDE_DOMESTICA"
$NatNome    = "NAT_REDE_DOMESTICA"
$Gateway    = "10.50.0.1"
$Prefixo    = 24
$Rede       = "10.50.0.0/24"
$VMs        = @("SRV-IOT-UBUNTU", "SRV-PRINCIPAL", "KALI-AUDITORIA")

function Discos-Locais {
    Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | Sort-Object FreeSpace -Descending
}

function Achar-PastaVM([string]$nome) {
    foreach ($d in (Discos-Locais)) {
        $raiz = $d.DeviceID + "\"
        $r = Get-ChildItem -Path $raiz -Directory -Recurse -Depth 5 -Filter $nome -ErrorAction SilentlyContinue |
             Where-Object { Test-Path (Join-Path $_.FullName "Virtual Machines") } |
             Select-Object -First 1
        if ($r) { return $r.FullName }
    }
    return $null
}

function Achar-Arquivo7z([string]$nome) {
    foreach ($d in (Discos-Locais)) {
        $raiz = $d.DeviceID + "\"
        $r = Get-ChildItem -Path $raiz -File -Recurse -Depth 5 -Filter "$nome.7z" -ErrorAction SilentlyContinue |
             Select-Object -First 1
        if ($r) { return $r.FullName }
    }
    return $null
}

function Garantir-7zip {
    $exe = Join-Path $env:ProgramFiles "7-Zip\7z.exe"
    if (Test-Path $exe) { return $exe }
    Write-Host "  instalando o 7-Zip (necessario para extrair os .7z) ..."
    winget install --id 7zip.7zip -e --silent --accept-package-agreements --accept-source-agreements | Out-Null
    if (Test-Path $exe) { return $exe }
    throw "Nao consegui instalar o 7-Zip. Instale manualmente (7-zip.org) e rode de novo."
}

try {
    # ---------- 0. Hyper-V ----------
    if (-not (Get-Command Get-VM -ErrorAction SilentlyContinue) -or
        (Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V-All).State -ne "Enabled") {
        Write-Host "Hyper-V nao esta ativo. Ativando agora (requer Windows Pro/Enterprise) ..." -ForegroundColor Yellow
        Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V -All -NoRestart | Out-Null
        Write-Host ""
        Write-Host "Hyper-V ativado. REINICIE o computador e de duplo clique no IMPORTAR-LABORATORIO.bat de novo." -ForegroundColor Green
        return
    }

    # ---------- 1. localizar as VMs exportadas ----------
    Write-Host "[1/4] Procurando as VMs exportadas (pode demorar alguns minutos) ..." -ForegroundColor Cyan
    $origem = @{}
    foreach ($n in $VMs) {
        if ($ExportPath) {
            $p = Join-Path $ExportPath $n
            if (Test-Path (Join-Path $p "Virtual Machines")) { $origem[$n] = $p }
        } else {
            $p = Achar-PastaVM $n
            if ($p) { $origem[$n] = $p }
        }
    }

    # as que faltam: tentar achar o .7z e extrair
    $faltam = $VMs | Where-Object { -not $origem.ContainsKey($_) }
    foreach ($n in $faltam) {
        $z = Achar-Arquivo7z $n
        if ($z) {
            $sete = Garantir-7zip
            $discoMaior = (Discos-Locais | Select-Object -First 1).DeviceID
            $saida = if ($ExportPath) { $ExportPath } else { Join-Path $discoMaior "HyperV\EXPORTADO" }
            New-Item -ItemType Directory -Force -Path $saida | Out-Null
            Write-Host "  extraindo $z ..."
            & $sete x $z "-o$saida" -y | Out-Null
            $p = Join-Path $saida $n
            if (Test-Path (Join-Path $p "Virtual Machines")) { $origem[$n] = $p }
        }
    }

    $faltam = $VMs | Where-Object { -not $origem.ContainsKey($_) }
    if ($faltam) {
        throw ("Nao encontrei as VMs: " + ($faltam -join ", ") +
               ". Confirme que baixou/extraiu os arquivos, ou rode: .\99-importar-laboratorio.ps1 -ExportPath CAMINHO_DA_PASTA")
    }
    foreach ($n in $VMs) { Write-Host ("  {0}: {1}" -f $n, $origem[$n]) }

    # ---------- 2. destino (disco com mais espaco) ----------
    $tamanho = 0
    foreach ($n in $VMs) {
        $tamanho += (Get-ChildItem $origem[$n] -Recurse -File | Measure-Object Length -Sum).Sum
    }
    if (-not $Destino) {
        $melhor = Discos-Locais | Select-Object -First 1
        $Destino = Join-Path ($melhor.DeviceID + "\") "HyperV\LAB"
    }
    $disco = (Get-Item $Destino -ErrorAction SilentlyContinue)
    $letra = [System.IO.Path]::GetPathRoot($Destino)
    $livre = (Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='" + $letra.TrimEnd('\') + "'")).FreeSpace
    if ($livre -lt ($tamanho * 1.1)) {
        throw ("Espaco insuficiente em {0}: preciso de ~{1:N0} GB e ha {2:N0} GB livres." -f $letra, ($tamanho * 1.1 / 1GB), ($livre / 1GB))
    }
    Write-Host ("  as VMs serao guardadas em: {0}  (~{1:N0} GB)" -f $Destino, ($tamanho / 1GB))

    # ---------- 3. rede ----------
    Write-Host "[2/4] Criando a rede $SwitchNome ..." -ForegroundColor Cyan
    if (-not (Get-VMSwitch -Name $SwitchNome -ErrorAction SilentlyContinue)) {
        New-VMSwitch -Name $SwitchNome -SwitchType Internal | Out-Null
    }
    $ifAlias = "vEthernet ($SwitchNome)"
    if (-not (Get-NetIPAddress -InterfaceAlias $ifAlias -IPAddress $Gateway -ErrorAction SilentlyContinue)) {
        New-NetIPAddress -InterfaceAlias $ifAlias -IPAddress $Gateway -PrefixLength $Prefixo | Out-Null
    }
    if (-not (Get-NetNat -Name $NatNome -ErrorAction SilentlyContinue)) {
        if (Get-NetNat -ErrorAction SilentlyContinue) {
            Write-Warning "Ja existe outro NAT nesta maquina (WSL/Docker Desktop?). O Windows aceita so um NAT interno; se falhar, remova o outro."
        }
        New-NetNat -Name $NatNome -InternalIPInterfaceAddressPrefix $Rede | Out-Null
    }
    try { Set-NetConnectionProfile -InterfaceAlias $ifAlias -NetworkCategory Private } catch { }
    if (-not (Get-NetFirewallRule -DisplayName "LAB ICMPv4 entrada" -ErrorAction SilentlyContinue)) {
        New-NetFirewallRule -DisplayName "LAB ICMPv4 entrada" -Direction Inbound -Protocol ICMPv4 `
            -IcmpType 8 -Action Allow -Profile Private | Out-Null
    }

    # ---------- 4. importar ----------
    Write-Host "[3/4] Importando as VMs (copia os discos, pode demorar) ..." -ForegroundColor Cyan
    foreach ($n in $VMs) {
        if (Get-VM -Name $n -ErrorAction SilentlyContinue) {
            Write-Host "  $n ja existe - pulando" -ForegroundColor Yellow
            continue
        }
        $vmcx = Get-ChildItem -Path (Join-Path $origem[$n] "Virtual Machines") -Filter *.vmcx | Select-Object -First 1
        if (-not $vmcx) { throw "Arquivo .vmcx nao encontrado para $n" }
        $dest   = Join-Path $Destino $n
        $discos = Join-Path $dest "Discos"
        New-Item -ItemType Directory -Force -Path $dest, $discos | Out-Null
        Write-Host "  importando $n ..."
        Import-VM -Path $vmcx.FullName -Copy -GenerateNewId -VirtualMachinePath $dest -VhdDestinationPath $discos | Out-Null
        Get-VMNetworkAdapter -VMName $n | Connect-VMNetworkAdapter -SwitchName $SwitchNome
    }

    # ---------- 5. ligar ----------
    if (-not $SemIniciar) {
        Write-Host "[4/4] Ligando as VMs (Ubuntu primeiro) ..." -ForegroundColor Cyan
        foreach ($n in $VMs) {
            if ((Get-VM -Name $n).State -ne "Running") { Start-VM -Name $n }
            Start-Sleep -Seconds 25
        }
    }

    Write-Host ""
    Write-Host "PRONTO!" -ForegroundColor Green
    Write-Host "Aguarde ~2 minutos e abra no navegador: http://10.50.0.70:8080  (usuario admin, senha do painel)"
    Write-Host "Ubuntu: ssh labadmin@10.50.0.40 | Kali: ssh kali@10.50.0.100 | Windows Server: mstsc /v:10.50.0.10"
}
catch {
    Write-Host ""
    Write-Host ("ERRO: " + $_.Exception.Message) -ForegroundColor Red
}
finally {
    Write-Host ""
    Read-Host "Pressione Enter para fechar"
}
