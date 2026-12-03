# Clúster ABC GNU/Linux — notas de la práctica 4.3

Montado el 1 de diciembre de 2026. Todo vive en esta carpeta.

## Uso

```sh
cd ~/Documents/cluster-abc
./cluster.sh arranca     # maestro + 2 nodos por PXE, tarda unos 2 minutos
./cluster.sh ssh         # sesión en el maestro (usuario master, contraseña master)
./cluster.sh apaga       # apagado limpio
./cluster.sh             # lista de los demás comandos (capturas, teclear, clic...)
```

Dentro del maestro (terminal del escritorio o `./cluster.sh ssh`):

```sh
lamboot -v clusterhosts            # arranca LAM/MPI en los 3 equipos
lamnodes                           # nodos activos
mpicc pi_mpi.c -o pi_mpi
mpirun -np 3 ./pi_mpi 60000000
```

Monitor gráfico: icono "Cluster Monitor" del escritorio (Ganglia, http://127.0.0.1/ganglia/).

## Topología (para el diagrama)

| VM | vCPU / RAM / disco | Adaptadores | IP | Hostname |
|---|---|---|---|---|
| master | 2 / 2048 MB / 20 GB | 1: red interna (eth0) · 2: NAT (eth1) | eth0 192.168.0.1/24 fija · eth1 10.0.2.15 por DHCP de QEMU, gateway 10.0.2.2 | master |
| nodo1 | 1 / 1024 MB / sin disco | 1: red interna, arranque PXE | 192.168.0.4 por DHCP del maestro | node4 |
| nodo2 | 1 / 1024 MB / sin disco | 1: red interna, arranque PXE | 192.168.0.6 por DHCP del maestro | node6 |

- Host: MacBook Air M2, 8 núcleos, 8 GB RAM, macOS 26.5. Hipervisor: QEMU 11.1.3 emulando x86 (TCG).
- Red interna: switch virtual dentro del QEMU del maestro; no hay otro DHCP en ella.
- MAC: master 52:54:00:ab:c0:01 (eth0) y :02 (eth1); nodo1 :11; nodo2 :12.
- Protocolos, todos servidos por el maestro en eth0:
  - DHCP (`dhcpd3`): rango 192.168.0.2-254, entrega `pxelinux.0`.
  - TFTP (`in.tftpd`, `/tftpboot`): `pxelinux.0`, `vmlinuz-2.6.27-17-generic` e initrd.
  - NFS: `/node/nfs/node` (sistema raíz de los nodos) y `/home/master`.
  - SSH sin contraseña del maestro a los nodos.
  - LAM/MPI 7.1.2 (`lamd`) para MPI; Ganglia (`gmond`/`gmetad`) para monitoreo.
- Configuración exacta de QEMU: `capturas/00-hipervisor-qemu-configuracion.txt`.

## Resultado MPI (60 000 000 de intervalos)

| Procesos | Dónde corrieron | Tiempo |
|---|---|---|
| 1 | master | 19.88 s |
| 3 | master, node4, node6 | 7.37 s (2.7 veces más rápido) |

## Incidencias y cómo se resolvieron (para la bitácora)

1. **Mac con procesador ARM.** VMware Fusion y VirtualBox en Apple Silicon solo corren sistemas ARM y ABC
   es x86 de 32 bits. Solución: QEMU, que emula el procesador x86.
2. **ISO oficial truncada.** `ABCGNULinux_beta.iso` de ehu.eus declara 1687 MB pero el servidor solo entrega
   1638 MB; faltan el kernel, el initrd y el final del sistema de archivos, así que no arranca. Solución:
   `ABC_GNULinux_1.0rev2_x86.iso` de SourceForge, verificada con su MD5 `8372589d7a54a602094255862b60aa1e`.
3. **Orden de adaptadores y red fija.** ABC configura la primera tarjeta (`eth0`) como red del clúster con
   192.168.0.1 y su DHCP, y la segunda (`eth1`) para Internet. Por eso el adaptador 1 es la red interna y el
   2 es NAT (al revés del enunciado), y la red es 192.168.0.0/24 en vez de 192.168.100.0/24.
4. **Open MPI incompatible entre maestro y nodos.** El maestro trae Open MPI 1.3 y la imagen de los nodos
   1.2.7; `mpiexec.openmpi` fallaba con `orted: unknown option "--daemonize"`. Solución: LAM/MPI 7.1.2, igual
   en ambos lados y además el `mpicc`/`mpirun` por defecto de ABC.
5. **`mpirun` colgado: nodos con el mismo nombre.** Los nodos comparten un solo sistema por NFS, todos se
   llamaban `node` y comparten `/tmp`; LAM guarda su sesión en `/tmp/lam-master@<hostname>` y un nodo le
   borraba la sesión al otro. Solución: cada nodo se nombra `node` + último octeto de su IP al arrancar
   (`/node/nfs/node/etc/rc.local`).
6. **Resolución de nombres de 23 s.** ABC trae DNS de un proveedor español inalcanzable, y `lamboot`,
   `lamnodes` y `mpirun` tardaban más de un minuto. Solución: nombres de los nodos en `/etc/hosts` del
   maestro y de la imagen de los nodos. `lamboot` pasó de ~100 s a ~3 s.
7. **macOS frenaba la VM del maestro.** Con la ventana tapada, App Nap bajaba su prioridad y el maestro
   corría hasta 5 veces más lento. Solución: `defaults write qemu-system-i386 NSAppSleepDisabled -bool YES`.
8. **Hora distinta en los nodos.** La imagen de los nodos venía en zona Europe/Madrid. Solución: reloj de
   las VMs en UTC (`-rtc base=utc`) y zona America/Mexico_City en la imagen de los nodos.

## Cambios hechos sobre el ABC original (dentro del maestro)

- `/node/nfs/node/etc/rc.local`: hostname propio por nodo (original en `rc.local.orig`).
- `/etc/hosts` y `/node/nfs/node/etc/hosts`: nombres 192.168.0.x (originales en `hosts.orig`).
- `/node/nfs/node/etc/localtime` y `timezone`: America/Mexico_City.
- Teclado del escritorio: latinoamericano. Programa `~/pi_mpi.c` (copia en `mpi/pi_mpi.c`).

## Reporte

- PDF para entregar (17 páginas): lo crea `reporte/generar.sh` en esta carpeta, con el nombre que diga
  `ARCHIVO_PDF` en `.env`. Los nombres, números de control y docente de la portada también salen de `.env`,
  que no se sube al repositorio (plantilla en `.env.example`).
- Fuente: `reporte/reporte.html`. Después de editarlo, `reporte/generar.sh` vuelve a crear el PDF (usa Chrome).
- Diagrama: `reporte/topologia.drawio` (se abre en draw.io o app.diagrams.net). Si se cambia, exportarlo otra
  vez a `reporte/topologia.png`: `drawio -x -f png -s 2.5 -b 10 -o topologia.png topologia.drawio`.
- `reporte/hipervisor-*.command`: con el clúster encendido, muestran en la Terminal la configuración de QEMU
  de cada VM (son las capturas 26 y 27).
