#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#define MOCAT_TRUSTED_CORE_PATH "/Library/Application Support/Mocat/core/mihomo"

static volatile pid_t g_child_pid = -1;

static void forward_signal(int sig) {
    if (g_child_pid > 0) {
        kill(g_child_pid, sig);
    }
}

static int verify_trusted_binary(const char *path) {
    struct stat st;
    if (lstat(path, &st) != 0) {
        return -1;
    }
    /* Must be a regular, root-owned executable not writable by group or others. */
    if (!S_ISREG(st.st_mode) || st.st_uid != 0 || (st.st_mode & 0022) != 0 || (st.st_mode & 0100) == 0) {
        return -1;
    }
    return 0;
}

int main(int argc, char **argv) {
    /* Expected invocation: mocat-tun-runner -d <runtime-dir> -f <config-file> */
    if (argc != 5 || strcmp(argv[1], "-d") != 0 || strcmp(argv[3], "-f") != 0) {
        fprintf(stderr, "usage: mocat-tun-runner -d <dir> -f <config>\n");
        return 2;
    }

    if (verify_trusted_binary(MOCAT_TRUSTED_CORE_PATH) != 0) {
        fprintf(stderr, "mocat-tun-runner: untrusted or missing mihomo binary\n");
        return 3;
    }

    if (setuid(0) != 0 || setgid(0) != 0) {
        perror("mocat-tun-runner: setuid");
        return 4;
    }

    pid_t pid = fork();
    if (pid < 0) {
        perror("mocat-tun-runner: fork");
        return 5;
    }

    if (pid == 0) {
        freopen("/dev/null", "r", stdin);
        char *child_argv[] = {
            MOCAT_TRUSTED_CORE_PATH,
            "-d", argv[2],
            "-f", argv[4],
            NULL
        };
        char *clean_env[] = {
            "PATH=/usr/sbin:/usr/bin:/sbin:/bin",
            "LC_ALL=C",
            NULL
        };
        execve(MOCAT_TRUSTED_CORE_PATH, child_argv, clean_env);
        perror("mocat-tun-runner: execve");
        _exit(127);
    }

    g_child_pid = pid;
    signal(SIGTERM, forward_signal);
    signal(SIGINT, forward_signal);

    /* Watch parent lifecycle pipe (stdin). EOF means Mocat stopped, quit, or crashed. */
    struct pollfd pfd;
    pfd.fd = STDIN_FILENO;
    pfd.events = POLLIN | POLLHUP | POLLERR;

    int child_status = 0;
    for (;;) {
        pid_t w = waitpid(pid, &child_status, WNOHANG);
        if (w == pid) {
            return WIFEXITED(child_status) ? WEXITSTATUS(child_status) : 1;
        }

        int rc = poll(&pfd, 1, 200);
        if (rc > 0) {
            if (pfd.revents & (POLLHUP | POLLERR | POLLNVAL)) {
                break;
            }
            if (pfd.revents & POLLIN) {
                char buf[64];
                if (read(STDIN_FILENO, buf, sizeof(buf)) <= 0) {
                    break;
                }
            }
        }
    }

    /* Gracefully stop mihomo so utun and DNS are restored cleanly. */
    kill(pid, SIGTERM);
    for (int i = 0; i < 18; ++i) {
        if (waitpid(pid, &child_status, WNOHANG) == pid) {
            return 0;
        }
        usleep(100000); /* 100ms, total 1.8s */
    }
    kill(pid, SIGKILL);
    waitpid(pid, &child_status, 0);
    return 0;
}
