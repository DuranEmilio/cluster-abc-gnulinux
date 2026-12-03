/* pi_mpi.c - Calculo distribuido de pi con MPI.
 *
 * Integra 4/(1+x^2) en [0,1] con la regla del punto medio. Los n intervalos se
 * reparten entre los procesos (el proceso r toma los intervalos r, r+p, r+2p...),
 * cada uno calcula su suma parcial y el proceso 0 las junta con MPI_Reduce.
 *
 * Cada proceso imprime en que nodo corrio. Los nodos de ABC GNU/Linux comparten
 * el mismo sistema por NFS y por eso todos se llaman "node": para distinguirlos
 * se imprime tambien su IP en la red del cluster (192.168.0.x).
 *
 * En ABC GNU/Linux mpicc y mpirun son los de LAM/MPI 7.1.2:
 *   lamboot -v ~/clusterhosts        (una vez: arranca LAM en el maestro y los nodos)
 *   mpicc pi_mpi.c -o pi_mpi
 *   mpirun -np 3 ./pi_mpi [intervalos]
 */
#include <stdio.h>
#include <string.h>
#include <ifaddrs.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <mpi.h>

static void ip_del_cluster(char *salida, size_t n)
{
    struct ifaddrs *lista, *i;

    strncpy(salida, "sin-ip", n);
    if (getifaddrs(&lista) != 0)
        return;
    for (i = lista; i != NULL; i = i->ifa_next) {
        if (i->ifa_addr != NULL && i->ifa_addr->sa_family == AF_INET) {
            const char *ip = inet_ntoa(((struct sockaddr_in *)i->ifa_addr)->sin_addr);
            if (strncmp(ip, "192.168.0.", 10) == 0) {
                strncpy(salida, ip, n);
                break;
            }
        }
    }
    freeifaddrs(lista);
}

int main(int argc, char **argv)
{
    const double PI_REF = 3.141592653589793238462643;
    char host[MPI_MAX_PROCESSOR_NAME], ip[32];
    long n = 20000000, i;
    int rango, procesos, len;
    double h, x, parcial = 0.0, pi = 0.0, t_inicio, t0, t1;

    MPI_Init(&argc, &argv);
    MPI_Comm_rank(MPI_COMM_WORLD, &rango);
    MPI_Comm_size(MPI_COMM_WORLD, &procesos);
    MPI_Get_processor_name(host, &len);
    ip_del_cluster(ip, sizeof ip);

    t_inicio = MPI_Wtime();
    if (rango == 0 && argc > 1)
        sscanf(argv[1], "%ld", &n);
    MPI_Bcast(&n, 1, MPI_LONG, 0, MPI_COMM_WORLD);

    t0 = MPI_Wtime();
    h = 1.0 / (double)n;
    for (i = rango; i < n; i += procesos) {
        x = h * ((double)i + 0.5);
        parcial += 4.0 / (1.0 + x * x);
    }
    parcial *= h;
    t1 = MPI_Wtime();

    printf("Proceso %d de %d en %s (%s): suma parcial = %.12f en %.2f s\n",
           rango, procesos, host, ip, parcial, t1 - t0);
    fflush(stdout);

    MPI_Reduce(&parcial, &pi, 1, MPI_DOUBLE, MPI_SUM, 0, MPI_COMM_WORLD);

    if (rango == 0) {
        printf("----------------------------------------------------------\n");
        printf("pi calculado = %.15f\n", pi);
        printf("pi real      = %.15f\n", PI_REF);
        printf("error        = %.3e\n", pi > PI_REF ? pi - PI_REF : PI_REF - pi);
        printf("intervalos   = %ld repartidos entre %d procesos\n", n, procesos);
        printf("tiempo total = %.2f s\n", MPI_Wtime() - t_inicio);
    }

    MPI_Finalize();
    return 0;
}
