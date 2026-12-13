# Test image: Debian with systemd as PID 1, systemd-telegram installed,
# and curl replaced by a stub that stores what would be sent.
#
#   docker build --build-context src=.. -t systemd-telegram-test .
#
# Offline: pass a base image with Debian trixie and a directory with the .deb
# files (and their missing dependencies) as build context "debs":
#   --build-arg BASE=<image> --build-context debs=<dir>
ARG BASE=debian:trixie

FROM scratch AS debs

FROM ${BASE}
RUN --mount=type=bind,from=debs,target=/debs \
    if ls /debs/*.deb >/dev/null 2>&1; then \
      mkdir -p -m 1777 /tmp && mkdir -p /home /root /run /opt && pwconv && grpconv && dpkg -i /debs/libsystemd-shared_*.deb /debs/libapparmor1_*.deb && dpkg -i /debs/systemd_*.deb && dpkg -i /debs/*.deb; \
    else \
      apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        systemd systemd-sysv dbus dbus-user-session libpam-systemd make; \
    fi \
 && useradd -m -u 1001 -s /bin/bash alice \
 && systemctl mask getty@.service console-getty.service
COPY curl-stub /usr/local/sbin/curl
COPY --from=src . /src
RUN cd /src && make install
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
