# Timestamp fixo para builds reproduzíveis: estabiliza o installtime/tid do
# rpmdb, a compilação do akmods e o initramfs gerado pelo dracut.
# Pode ser sobrescrito com: podman build --build-arg SOURCE_DATE_EPOCH=...
ARG SOURCE_DATE_EPOCH=1764038400

# =============================================================================
# Estágio 1: módulo NVIDIA (akmods) alinhado ao kernel da imagem
# =============================================================================
FROM quay.io/fedora/fedora-bootc:45 AS builder

ARG SOURCE_DATE_EPOCH

# Chave GPG oficial do negativo17, versionada em security/keys/.
# Fingerprint: 0C5D 0F47 0484 AE2F C40A 9B65 97F3 0089 93E8 909B
COPY security/keys/RPM-GPG-KEY-slaanesh /tmp/RPM-GPG-KEY-slaanesh

RUN export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH}" && \
    dnf5 -y upgrade 'kernel*' --refresh && \
    KERNEL_VERSION="$(rpm -q kernel-core --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}')" && \
    dnf5 -y install "kernel-devel-${KERNEL_VERSION}" && \
    echo "cd037a2d00bd3126e808d53921e28ca7bafabc1834abd675d4ad4b5b4d850f49  /tmp/RPM-GPG-KEY-slaanesh" | sha256sum -c - && \
    rpm --import /tmp/RPM-GPG-KEY-slaanesh && \
    curl --fail --silent --show-error --location --retry 3 \
      --output /etc/yum.repos.d/fedora-nvidia-580.repo \
      https://negativo17.org/repos/fedora-nvidia-580.repo && \
    dnf5 install -y nvidia-driver nvidia-driver-cuda && \
    nvver="$(rpm -q --qf '%{VERSION}' nvidia-kmod-common)" && \
    kmodrpm="$(find /var/cache/akmods/nvidia -maxdepth 1 \
      -name "kmod-nvidia-${KERNEL_VERSION}-${nvver}-*.rpm" -print -quit 2>/dev/null || true)" && \
    if [ -z "$kmodrpm" ]; then \
      touch /tmp/akmods-start && \
      akmods --kernels "$KERNEL_VERSION" && \
      kmodrpm="$(find /var/cache/akmods/nvidia -maxdepth 1 \
        -name "kmod-nvidia-${KERNEL_VERSION}-*.rpm" -newer /tmp/akmods-start -print -quit 2>/dev/null || true)"; \
    fi && \
    if [ -z "$kmodrpm" ]; then \
      kmodrpm="$(find /var/cache/akmods/nvidia -maxdepth 1 \
        -name "kmod-nvidia-${KERNEL_VERSION}-*.rpm" -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -n1 | cut -d' ' -f2-)"; \
    fi && \
    test -n "$kmodrpm" && \
    mkdir -p /run/kmod-out && \
    cp "$kmodrpm" /run/kmod-out/

# =============================================================================
# Estágio 2: imagem final
# =============================================================================
FROM quay.io/fedora/fedora-bootc:45 AS final

ARG SOURCE_DATE_EPOCH

# Entradas usadas durante o build (artefatos do builder, listas e repositórios).
COPY --from=builder /etc/yum.repos.d/fedora-nvidia-580.repo \
    /run/kmod-out/kmod-nvidia*.rpm \
    /run/build-inputs/
COPY config/yum.repos.d/ /run/build-inputs/yum.repos.d/
COPY config/nvidia/nvidia_packages \
    config/packages/pacotes_necessarios \
    config/packages/pacotes_desktop \
    security/keys/ \
    /run/build-inputs/

# 1. Repositórios, kernel, NVIDIA, Atrium, Umbriel e demais pacotes em uma
# única transação de camada, seguida do initramfs determinístico.
# Só o kernel é atualizado: o restante da base já vem da tag fedora-bootc:45
# (reconstruída diariamente); um "dnf upgrade" completo criaria uma camada
# grande e volátil que o bootc upgrade teria de baixar de novo a cada build.
RUN export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH}" && \
    install -m644 /run/build-inputs/fedora-nvidia-580.repo \
      /run/build-inputs/yum.repos.d/*.repo /etc/yum.repos.d/ && \
    install -m644 /run/build-inputs/RPM-GPG-KEY-* /etc/pki/rpm-gpg/ && \
    rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-slaanesh \
      /etc/pki/rpm-gpg/RPM-GPG-KEY-copr-atrium \
      /etc/pki/rpm-gpg/RPM-GPG-KEY-copr-umbriel && \
    dnf5 -y upgrade --refresh 'kernel*' && \
    kver="$(rpm -q kernel-core --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}')" && \
    dnf5 -y install --setopt=tsflags=nodocs "kernel-modules-extra-${kver}" && \
    dnf5 download --destdir=/run/build-inputs nvidia-kmod-common nvidia-driver-cuda && \
    for pkg in /run/build-inputs/nvidia-kmod-common*.rpm /run/build-inputs/nvidia-driver-cuda*.rpm; do \
      LC_ALL=C rpmkeys --checksig "$pkg" | grep -q 'signatures OK' || \
        { echo "ERRO: pacote sem assinatura valida: $pkg"; exit 1; }; \
    done && \
    rpm -vi --nodeps /run/build-inputs/nvidia-kmod-common*.rpm /run/build-inputs/nvidia-driver-cuda*.rpm && \
    dnf5 install --setopt=tsflags=nodocs -y $(grep -v '^#' /run/build-inputs/nvidia_packages) && \
    dnf5 -y install /run/build-inputs/kmod-nvidia-*.rpm && \
    dnf5 install --setopt=tsflags=nodocs -y \
      --exclude=waybar,fuzzel,alacritty,swaylock \
      $(grep -v '^#' /run/build-inputs/pacotes_necessarios) \
      $(grep -v '^#' /run/build-inputs/pacotes_desktop) && \
    dracut --force --reproducible --no-hostonly \
      --kver "$kver" "/usr/lib/modules/${kver}/initramfs.img" && \
    dnf5 clean all && \
    rm -rf /run/build-inputs /var/lib/dnf/* /var/log/* /tmp/* /var/tmp/* && \
    find /var/cache -mindepth 1 -maxdepth 1 ! -name akmods -exec rm -rf {} +

# Configurações finais, política de assinatura e SELinux.
COPY config/ /run/build-inputs/config/
COPY security/ /run/build-inputs/security/

# 2. Arquivos voláteis da base em componente próprio no rechunk; configurações,
# PAM/SELinux do Atrium, serviços e limpeza em uma única camada.
RUN for p in \
      /usr/lib/sysimage/rpm-ostree-base-db \
      /etc/pki/ca-trust/extracted/java/cacerts \
      /usr/share/rpm-ostree/treefile.json \
      /usr/lib/bootupd/updates/EFI.json; do \
      if [ -e "$p" ]; then \
        setfattr -n user.component -v "base-volatil" "$p" || exit 1; \
      else \
        echo "AVISO: caminho volátil não encontrado: $p"; \
      fi; \
    done && \
    test -f /run/build-inputs/security/cosign.pub || \
      { echo "ERRO: crie security/cosign.pub com 'cosign generate-key-pair'"; exit 1; } && \
    install -Dm644 /run/build-inputs/config/nvidia/10-nvidia-args.toml /usr/lib/bootc/kargs.d/10-nvidia-args.toml && \
    install -Dm644 /run/build-inputs/config/nvidia/50-niri-application-profile.json \
      /etc/nvidia/nvidia-application-profiles-rc.d/50-niri.json && \
    install -Dm644 /run/build-inputs/config/system/locale.conf /etc/locale.conf && \
    install -Dm644 /run/build-inputs/config/system/vconsole.conf /etc/vconsole.conf && \
    install -Dm644 /run/build-inputs/config/system/zram-generator.conf /etc/systemd/zram-generator.conf && \
    install -Dm644 /run/build-inputs/config/flatpak/flatpaks.preinstall /usr/share/flatpak/preinstall.d/flatpaks.preinstall && \
    install -Dm644 /run/build-inputs/config/systemd/post-install.service /usr/lib/systemd/system/post-install.service && \
    install -Dm644 /run/build-inputs/config/systemd/post-install.timer /usr/lib/systemd/system/post-install.timer && \
    install -Dm644 /run/build-inputs/config/systemd/systemd-sysusers.service.d/10-bootc.conf \
      /usr/lib/systemd/system/systemd-sysusers.service.d/10-bootc.conf && \
    install -Dm644 /run/build-inputs/security/policy.json /etc/containers/policy.json && \
    install -Dm644 /run/build-inputs/security/registries.d/ghcr.yaml /etc/containers/registries.d/ghcr.yaml && \
    install -Dm644 /run/build-inputs/security/cosign.pub /etc/pki/containers/bootc.pub && \
    install -Dm644 /run/build-inputs/config/skel/.config/niri/config.kdl /etc/skel/.config/niri/config.kdl && \
    install -Dm644 /run/build-inputs/config/umbriel/config.toml /etc/xdg/umbriel/config.toml && \
    install -Dm644 /run/build-inputs/config/skel/.config/kitty/kitty.conf /etc/skel/.config/kitty/kitty.conf && \
    install -Dm644 /run/build-inputs/config/skel/.config/kitty/current-theme.conf /etc/skel/.config/kitty/current-theme.conf && \
    install -Dm755 /run/build-inputs/config/skel/bin/record-area.sh /etc/skel/bin/record-area.sh && \
    install -Dm644 /run/build-inputs/config/kitty/fedora_logo_ajustada.png /usr/share/kitty/fedora_logo_ajustada.png && \
    install -Dm644 /run/build-inputs/config/skel/.config/kitty/kitty.conf /etc/xdg/kitty/kitty.conf && \
    install -Dm644 /run/build-inputs/config/skel/.config/kitty/current-theme.conf /etc/xdg/kitty/current-theme.conf && \
    install -Dm644 /run/build-inputs/config/sysusers.d/zz-atrium-groups.conf /usr/lib/sysusers.d/zz-atrium-groups.conf && \
    install -Dm644 /run/build-inputs/config/tmpfiles.d/99-display-manager.conf /usr/lib/tmpfiles.d/99-display-manager.conf && \
    sed -i \
      -e 's/^auth[[:space:]]\+include[[:space:]]\+system-auth/auth     substack    system-auth/' \
      -e '/auth.*pam_gnome_keyring\.so/a -auth    optional    pam_oo7.so' \
      -e '/session.*pam_gnome_keyring\.so.*auto_start/a -session optional    pam_oo7.so auto_start' \
      /etc/pam.d/atrium && \
    grep -q '^auth[[:space:]]*substack[[:space:]]*system-auth' /etc/pam.d/atrium && \
    [ "$(grep -c 'pam_oo7\.so' /etc/pam.d/atrium)" -eq 2 ] && \
    checkmodule -M -m -o /tmp/atrium-local.mod /usr/share/atrium/selinux/atrium-local.te && \
    semodule_package -o /tmp/atrium-local.pp -m /tmp/atrium-local.mod && \
    semodule -n -s targeted -i /tmp/atrium-local.pp && \
    rm -f /tmp/atrium-local.mod /tmp/atrium-local.pp && \
    semodule -l | awk '{print $1}' | grep -qx atrium-local && \
    { semanage fcontext -a -t xdm_exec_t /usr/bin/atrium 2>/dev/null || \
      semanage fcontext -m -t xdm_exec_t /usr/bin/atrium; } && \
    { semanage fcontext -a -t xdm_var_lib_t '/var/lib/atrium(/.*)?' 2>/dev/null || \
      semanage fcontext -m -t xdm_var_lib_t '/var/lib/atrium(/.*)?'; } && \
    systemd-sysusers && \
    systemd-tmpfiles --create /usr/lib/tmpfiles.d/atrium.conf && \
    mkdir -vp /var/opt /var/usrlocal && \
    rm -rfv /opt /usr/local && \
    ln -vrs /var/opt /opt && \
    ln -vrs /var/usrlocal /usr/local && \
    systemctl enable post-install.timer spice-vdagentd.service && \
    systemctl --global enable oo7-daemon.service && \
    systemctl enable --force atrium.service && \
    systemctl mask systemd-remount-fs.service akmods-keygen@akmods-keygen.service && \
    if command -v restorecon >/dev/null 2>&1; then \
      restorecon -RFv /etc/containers /etc/pki/containers /usr/bin/atrium /var/lib/atrium; \
    fi && \
    rm -f /usr/lib/sysimage/libdnf5/transaction_history.sqlite* && \
    rm -rf /run/build-inputs /var/lib/dnf/* /var/log/* /tmp/* /var/tmp/* && \
    find /var/cache -mindepth 1 -maxdepth 1 ! -name akmods -exec rm -rf {} + && \
    bootc container lint
