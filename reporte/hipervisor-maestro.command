#!/bin/bash
cd ~/Documents/cluster-abc || exit 1
printf '\e[8;50;104t'; sleep 1; clear
echo "$(whoami)@$(hostname -s)    $(date '+%d/%m/%Y %H:%M:%S')"
echo "Host: macOS $(sw_vers -productVersion) ($(uname -m))    Hipervisor: $(/opt/homebrew/bin/qemu-system-i386 --version | head -1)"
echo
echo "=== VM MAESTRO: proceso de QEMU en ejecucion y sus opciones (ps -axo pid,args) ==="
ps -axo pid=,args= | grep '[n]ame ABC master' | perl -pe 's/ -/\n      -/g'
echo
echo "=== VM MAESTRO: adaptadores de red en el hipervisor (monitor de QEMU: info network) ==="
./cluster.sh hmp master 'info network'
echo
echo "=== VM MAESTRO: discos (monitor de QEMU: info block) ==="
./cluster.sh hmp master 'info block' | grep -v '^$'
sleep 900
