#!/bin/sh
# Clúster ABC GNU/Linux emulado con QEMU (x86 de 32 bits sobre Apple Silicon, sin KVM).
# Red interna = hub virtual dentro del QEMU del maestro; cada nodo se conecta a él por TCP local,
# así no hay ningún otro DHCP en esa red: el único es el del maestro.
#
#   ./cluster.sh arranca          enciende todo: maestro desde su disco y luego los 2 nodos por PXE
#   ./cluster.sh apaga            apaga todo (detiene LAM, apaga el maestro y cierra los nodos)
#   ./cluster.sh master [cd|hd]   arranca solo el maestro (cd = desde la ISO, hd = desde su disco)
#   ./cluster.sh nodo N           arranca el nodo N (1 o 2) por PXE, sin disco. El maestro va primero.
#   ./cluster.sh foto VM NOMBRE   guarda capturas/NOMBRE.png con la pantalla de VM (master, nodo1, nodo2)
#   ./cluster.sh ssh ['cmd']      abre una sesión (o ejecuta cmd) en el maestro como usuario master
#   ./cluster.sh hmp VM 'cmd'     manda un comando al monitor de QEMU de esa VM
#   ./cluster.sh teclea VM 'txt'  teclea texto en la VM (\n = Enter; distribución de teclado latinoamericana)
#   ./cluster.sh clic VM X Y [W H] clic izquierdo en el pixel X,Y de la pantalla de VM (W H = resolución, 1024 768)
cd "$(dirname "$0")" || exit 1
mkdir -p run   # sockets y logs de QEMU; no se sube al repositorio
Q=/opt/homebrew/bin/qemu-system-i386
ISO=iso/ABC_GNULinux_1.0rev2_x86.iso
COMUN="-M pc -accel tcg -rtc base=utc -vga std -usb -device usb-tablet"   # ABC lee el reloj de la placa como UTC

hmp() { printf '%s\n' "$2" | nc -U "run/$1.mon" | tr -d '\r' | sed '1,2d;$d'; }

case "$1" in
master)
  [ "$2" = hd ] && ARR="-boot c" || ARR="-boot d -cdrom $ISO"
  # ABC usa la PRIMERA tarjeta (eth0) para el clúster y la segunda (eth1) para Internet.
  exec $Q $COMUN -name "ABC master" -m 2048 -smp 2 $ARR \
    -drive file=vm/master.qcow2,if=ide,media=disk \
    -netdev hubport,id=lan,hubid=0 -device e1000,netdev=lan,mac=52:54:00:ab:c0:01 \
    -netdev socket,id=s1,listen=127.0.0.1:10001 -netdev hubport,id=hp1,hubid=0,netdev=s1 \
    -netdev socket,id=s2,listen=127.0.0.1:10002 -netdev hubport,id=hp2,hubid=0,netdev=s2 \
    -netdev user,id=wan,hostfwd=tcp:127.0.0.1:2222-:22 -device e1000,netdev=wan,mac=52:54:00:ab:c0:02 \
    -monitor unix:run/master.mon,server,nowait -qmp unix:run/master.qmp,server,nowait ;;
nodo)
  exec $Q $COMUN -name "ABC nodo$2" -m 1024 -boot n \
    -netdev socket,id=lan,connect=127.0.0.1:1000$2 -device e1000,netdev=lan,mac=52:54:00:ab:c0:1$2 \
    -monitor unix:run/nodo$2.mon,server,nowait -qmp unix:run/nodo$2.qmp,server,nowait ;;
arranca)
  nohup "$0" master hd > run/master.log 2>&1 < /dev/null &
  echo "Esperando al maestro (1-2 min)..."; until "$0" ssh true 2>/dev/null; do sleep 5; done
  "$0" ssh 'echo 192.168.0.1 > ~/clusterhosts'    # cada nodo se vuelve a apuntar solo al arrancar
  for n in 1 2; do nohup "$0" nodo $n > run/nodo$n.log 2>&1 < /dev/null & sleep 15; done
  echo "Esperando a los nodos (1-2 min)..."
  until [ "$("$0" ssh 'wc -l < ~/clusterhosts')" -ge 3 ]; do sleep 5; done
  echo "Clúster arriba:"; "$0" ssh 'cat ~/clusterhosts' ;;
apaga)
  "$0" ssh 'lamhalt > /dev/null 2>&1 & sleep 5; echo master | sudo -S poweroff 2> /dev/null'
  for n in 1 2; do printf 'quit\n' | nc -U run/nodo$n.mon > /dev/null 2>&1; done ;;
foto)
  hmp "$2" "screendump capturas/$3.png -f png"; ls -l "capturas/$3.png" ;;
ssh)
  # El SSH del maestro es de 2009: hay que aceptarle algoritmos viejos. Entra por el NAT (puerto 2222).
  printf '#!/bin/sh\necho master\n' > run/ap.sh; chmod +x run/ap.sh; shift
  SSH_ASKPASS="$PWD/run/ap.sh" SSH_ASKPASS_REQUIRE=force exec ssh -p 2222 -o UserKnownHostsFile=/dev/null \
    -o StrictHostKeyChecking=no -o LogLevel=ERROR -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAuthentication=no \
    -o ConnectTimeout=10 \
    -o KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1 master@127.0.0.1 "$@" ;;
hmp)
  hmp "$2" "$3" ;;
teclea)
  python3 -I - "$3" <<'EOF' | nc -U "run/$2.mon" >/dev/null
import sys
# El escritorio del maestro usa teclado "Latin American": estas son sus posiciones de tecla.
m = {' ': 'spc', '\n': 'ret', '-': 'slash', '_': 'shift-slash', '.': 'dot', ',': 'comma',
     ';': 'shift-comma', ':': 'shift-dot', '/': 'shift-7', '=': 'shift-0', '(': 'shift-8',
     ')': 'shift-9', '"': 'shift-2', "'": 'minus', '?': 'shift-minus', '+': 'bracket_right',
     '*': 'shift-bracket_right', '~': 'alt_r-bracket_right', '|': 'grave_accent', '<': 'less',
     '>': 'shift-less', '&': 'shift-6', '$': 'shift-4', '#': 'shift-3', '!': 'shift-1',
     '%': 'shift-5', '{': 'apostrophe', '}': 'backslash', '[': 'shift-apostrophe',
     ']': 'shift-backslash', '@': 'alt_r-q', '\\': 'alt_r-minus'}
import time
for c in sys.argv[1].replace('\\n', '\n'):
    print('sendkey', m.get(c) or ('shift-' + c.lower() if c.isupper() else c), flush=True)
    time.sleep(0.14)  # sin pausa QEMU llena su cola de teclas, pierde eventos y la tecla se queda pegada
EOF
  ;;
clic)
  python3 -I - "run/$2.qmp" "$3" "$4" "${5:-1024}" "${6:-768}" <<'EOF'
import sys, json, socket, time
p = sys.argv[1]; x, y, w, h = map(int, sys.argv[2:6])
s = socket.socket(socket.AF_UNIX); s.connect(p); f = s.makefile('rw')
def cmd(c, **a):
    f.write(json.dumps({'execute': c, 'arguments': a}) + '\n'); f.flush()
    while True:
        r = json.loads(f.readline())
        if 'return' in r or 'error' in r: return r
f.readline(); cmd('qmp_capabilities')
ev = lambda *e: cmd('input-send-event', events=list(e))
ab = lambda ax, v: {'type': 'abs', 'data': {'axis': ax, 'value': v}}
bt = lambda d: {'type': 'btn', 'data': {'button': 'left', 'down': d}}
ev(ab('x', x * 32767 // w), ab('y', y * 32767 // h)); time.sleep(.15)
ev(bt(True)); time.sleep(.1); ev(bt(False))
EOF
  ;;
*)
  sed -n '2,15p' "$0" ;;
esac
