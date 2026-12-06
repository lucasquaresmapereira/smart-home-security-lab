# Smart Home Security Lab

Laboratório de segurança para Smart Home com Hyper-V e Docker:
câmeras e sensores simulados em containers, dashboard de monitoramento,
regras de firewall e testes de conectividade.

## Máquinas virtuais
- SRV-IOT-UBUNTU (10.50.0.40): containers Docker dos dispositivos
- SRV-PRINCIPAL (10.50.0.10): Windows Server
- KALI-AUDITORIA (10.50.0.100): auditoria e testes

Rede: REDE_DOMESTICA (10.50.0.0/24, com NAT)
Dashboard: http://10.50.0.70:8080

## Importação do laboratório
O script `99-importar-laboratorio.ps1`, executado pelo `IMPORTAR-LABORATORIO.bat`, automatiza a montagem do ambiente em um Windows Pro/Enterprise com Hyper-V:
- pede permissão de administrador e ativa o Hyper-V, se necessário;
- localiza as VMs exportadas nos discos do computador;
- cria a rede REDE_DOMESTICA (10.50.0.0/24, com NAT);
- importa e liga as VMs.

> Os arquivos das VMs não estão neste repositório por causa do tamanho (vários GB).

## Disciplinas envolvidas
- Computer Architecture and Organization
- Computer Networks
- Cyber Security
- Server and Data Center Administration

## Autor
Lucas Quaresma Pereira • UniFecaf
