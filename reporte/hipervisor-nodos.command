#!/bin/bash
cd ~/Documents/cluster-abc || exit 1
printf '\e[8;56;104t'; sleep 1; clear
echo "$(whoami)@$(hostname -s)    $(date '+%d/%m/%Y %H:%M:%S')"
echo "Host: macOS $(sw_vers -productVersion) ($(uname -m))    Hipervisor: $(/opt/homebrew/bin/qemu-system-i386 --version | head -1)"
for n in 1 2; do
  echo
  echo "=== VM NODO $n: proceso de QEMU en ejecucion y sus opciones (ps -axo pid,args) ==="
  ps -axo pid=,args= | grep "[n]ame ABC nodo$n" | perl -pe 's/ -/\n      -/g'
  echo "--- adaptador de red (monitor de QEMU: info network)"
  ./cluster.sh hmp nodo$n 'info network'
  echo "--- discos (monitor de QEMU: info block): no hay disco duro"
  ./cluster.sh hmp nodo$n 'info block' | grep -v '^$'
done
sleep 900
