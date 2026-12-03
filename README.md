# Clúster Beowulf con ABC GNU/Linux sobre QEMU

Práctica de laboratorio 4.3 de **Arquitectura de Computadoras** (SCD-1003, Tema 4: procesamiento paralelo),
Instituto Tecnológico de Colima, diciembre de 2026. Trabajo en equipo de cuatro estudiantes de
Ingeniería en Sistemas Computacionales.

Un clúster de tres computadoras virtuales: un **nodo maestro** con ABC GNU/Linux instalado en disco y
**dos nodos de cómputo sin disco** que arrancan por red (PXE) desde el maestro. Sobre el clúster se compila
y ejecuta un programa MPI que calcula π repartiendo el trabajo entre los tres equipos.

La particularidad: ABC GNU/Linux es x86 de 32 bits (Ubuntu 9.04) y el equipo anfitrión es una Mac con
procesador Apple M2 (ARM). VirtualBox y VMware Fusion no pueden correr x86 ahí, así que todo el clúster
se **emula** con QEMU.

![Topología del clúster](reporte/topologia.png)

## Cómo funciona

El maestro da todos los servicios por su red interna (`eth0`, 192.168.0.1/24). Un nodo recorre esta
cadena cada vez que enciende:

1. **PXE + DHCP**: el nodo arranca por red; el maestro le asigna una IP y le indica el archivo `pxelinux.0`.
2. **TFTP**: el nodo descarga el cargador, el kernel y el initrd.
3. **NFS**: el nodo monta su sistema raíz (`/node/nfs/node`) y `/home/master` desde el maestro.
4. **SSH**: el maestro entra a los nodos sin contraseña.
5. **MPI** (LAM/MPI 7.1.2): `lamboot` y `mpirun` reparten los procesos entre `master`, `node4` y `node6`.

| VM | vCPU / RAM / disco | Red | IP | Hostname |
|---|---|---|---|---|
| master | 2 / 2048 MB / 20 GB | eth0: red interna · eth1: NAT | 192.168.0.1 (fija) · 10.0.2.15 | `master` |
| nodo1 | 1 / 1024 MB / sin disco | eth0: red interna, arranque PXE | 192.168.0.4 (DHCP del maestro) | `node4` |
| nodo2 | 1 / 1024 MB / sin disco | eth0: red interna, arranque PXE | 192.168.0.6 (DHCP del maestro) | `node6` |

La red interna es un hub virtual dentro del QEMU del maestro; cada nodo se conecta a él por un socket TCP
local, de modo que el único servidor DHCP de esa red es el del maestro.

## Resultado

Cálculo de π con 60 000 000 de intervalos (`mpi/pi_mpi.c`):

| Procesos | Dónde corrieron | Tiempo |
|---|---|---|
| 1 | master | 19.88 s |
| 3 | master, node4, node6 | 7.37 s |

2.7 veces más rápido con tres procesos (eficiencia de 90 %). No llega a 3 por el costo de comunicación
y porque las tres máquinas emuladas compiten por el mismo procesador físico.

## Qué hay en el repositorio

| Ruta | Contenido |
|---|---|
| `cluster.sh` | Enciende, apaga y controla las tres VMs (SSH, capturas de pantalla, teclado y ratón) |
| `mpi/pi_mpi.c` | Programa MPI de prueba |
| `mpi/rc.local.nodos` | Arreglo para que cada nodo tenga su propio hostname |
| `capturas/` | Evidencias: instalación, arranque PXE, servicios, SSH, MPI y Ganglia |
| `reporte/` | Fuente del reporte técnico (`reporte.html`), diagrama (`topologia.drawio`) y `generar.sh`, que crea el PDF |
| `.env.example` | Plantilla de los datos personales del reporte: integrantes, números de control y docente |
| `NOTAS.md` | Notas de trabajo: topología, las 8 incidencias y los cambios hechos sobre ABC |

No se incluyen:

- La ISO de ABC (1.3 GB) ni el disco del maestro (4.6 GB); abajo se explica cómo obtenerlos.
- El PDF del reporte ni los datos personales de sus autores, que van en un `.env` local
  (ver «Generar el reporte»).
- Las capturas `26` y `27`, que son ventanas de Terminal del equipo anfitrión. Lo que muestran está en
  texto en `capturas/00-hipervisor-qemu-configuracion.txt`; en un PDF generado desde un clon esas dos
  figuras salen vacías.

## Cómo reproducirlo

Probado en macOS con Apple Silicon y QEMU 11.1.3. Debería funcionar igual en cualquier equipo con
`qemu-system-i386`, `ssh`, `nc` y `python3` (cambiando la ruta de QEMU al inicio de `cluster.sh`).

```sh
brew install qemu
mkdir -p iso vm

# ISO de ABC GNU/Linux 1.0rev2 (la "beta" del sitio de la UPV/EHU llega truncada y no arranca)
curl -L -o iso/ABC_GNULinux_1.0rev2_x86.iso \
  https://downloads.sourceforge.net/project/abcgnulinux/1.0rev2/ISO/ABC_GNULinux_1.0rev2_x86.iso
md5 iso/ABC_GNULinux_1.0rev2_x86.iso    # 8372589d7a54a602094255862b60aa1e

# Disco del maestro e instalación desde la ISO
qemu-img create -f qcow2 vm/master.qcow2 20G
./cluster.sh master cd

# En macOS: evita que App Nap frene la VM cuando su ventana queda tapada
defaults write qemu-system-i386 NSAppSleepDisabled -bool YES
```

En la VM se instala ABC en el disco con el instalador del escritorio (capturas `03` a `10`), con usuario,
contraseña y nombre de equipo `master`. Después se aplican los ajustes de la sección
«Cambios hechos sobre el ABC original» de [`NOTAS.md`](NOTAS.md); el más importante es copiar
`mpi/rc.local.nodos` a `/node/nfs/node/etc/rc.local` del maestro, porque sin él `mpirun` se queda colgado.

Uso diario:

```sh
./cluster.sh arranca     # maestro + 2 nodos por PXE, tarda unos 2 minutos
./cluster.sh ssh         # sesión en el maestro
./cluster.sh apaga       # apagado limpio
./cluster.sh             # lista de los demás comandos
```

Dentro del maestro:

```sh
lamboot -v clusterhosts            # arranca LAM/MPI en los 3 equipos
lamnodes                           # nodos activos
mpicc pi_mpi.c -o pi_mpi
mpirun -np 3 ./pi_mpi 60000000
```

El monitor gráfico es Ganglia: icono «Cluster Monitor» del escritorio del maestro.

## Problemas encontrados

Los ocho están explicados en [`NOTAS.md`](NOTAS.md) y en la bitácora del reporte. Los que más costaron:

- **Open MPI no funciona entre maestro y nodos**: traen versiones distintas (1.3 y 1.2.7). Se usa LAM/MPI,
  que es además el `mpicc`/`mpirun` por defecto de ABC.
- **`mpirun` colgado**: los nodos comparten un solo sistema por NFS, todos se llamaban `node` y se borraban
  entre sí la sesión de LAM en `/tmp`. Se resolvió dando a cada nodo un hostname con el último octeto de su IP.
- **Orden de los adaptadores**: ABC usa siempre la primera tarjeta para el clúster (192.168.0.1 y su DHCP)
  y la segunda para Internet.

## Generar el reporte

```sh
cp .env.example .env     # integrantes, números de control, docente y nombre del PDF
reporte/generar.sh       # reporte.html → PDF, usa Google Chrome
```

Sin `.env` se usan los datos de ejemplo de `.env.example`.

El diagrama se edita en draw.io (`reporte/topologia.drawio`) y se exporta de nuevo con
`drawio -x -f png -s 2.5 -b 10 -o topologia.png topologia.drawio`.

## Créditos

[ABC GNU/Linux](https://sourceforge.net/projects/abcgnulinux/) es obra de Iker Castaños Chavarri
(Dpto. de Ingeniería de Sistemas y Automática, UPV/EHU). Su guía rápida está en la carpeta
[`1.0rev2/Manual`](https://sourceforge.net/projects/abcgnulinux/files/1.0rev2/Manual/) del proyecto.
