# Fedora Bootc Imagem Personalizada

Este repositório contém a definição da imagem de sistema operacional baseada em **Fedora 45**, construída com `bootc`. O sistema é imutável, voltado para uso desktop com suporte a drivers Nvidia, compositores **niri** e **Umbriel**, shell **Noctalia** e gerenciador de login **Atrium**.

Além do `bootc`, a imagem utiliza o `bootc-base-imagectl` na etapa de rechunk do build para otimizar o processo de atualização, dividindo a imagem em camadas adicionais e reduzindo o volume de dados transferidos a cada update do bootc.

Para preservar esse reaproveitamento, o `Containerfile` evita `dnf upgrade` completo na imagem final: as atualizações de pacotes vêm da tag flutuante `fedora-bootc:45` e apenas o kernel é atualizado, para manter o módulo akmods da NVIDIA alinhado ao kernel do estágio de build. As instalações e as configurações finais ficam no menor número de camadas possível, e os arquivos voláteis da base são isolados no rechunk.

## Arquitetura do Projeto

- **Base:** [fedora-bootc](https://quay.io/repository/fedora/fedora-bootc) (Imagem OCI inicializável Oficial do projeto Fedora)
- **Interface:** niri e Umbriel (Wayland) + Noctalia Shell; login via Atrium (greeter GTK4 em Wayland com cage)
- **Drivers:** Nvidia via repositório Negativo17, incluídos na imagem; os módulos carregam depois do `switch_root` (não vão no initramfs)
- **Automação:** GitHub Actions com build diário às 01h16 (horário de Brasília)

## Estrutura de Arquivos

```text
.
├── Containerfile                 # build da imagem
├── config/
│   ├── nvidia/                   # driver NVIDIA (kargs, perfil e pacotes)
│   ├── packages/                 # listas de pacotes do sistema e do desktop
│   ├── umbriel/                  # configuração padrão do Umbriel
│   ├── yum.repos.d/              # repositórios COPR do Atrium e do Umbriel
│   ├── skel/                     # configs de niri/kitty/script para novos usuários
│   ├── sysusers.d/               # grupos do usuário atriumdm
│   ├── system/                   # locale, vconsole e zram
│   ├── systemd/                  # unidades systemd
│   ├── tmpfiles.d/               # display-manager.service -> atrium
│   └── flatpak/                  # Flatpaks pré-instalados
├── security/                     # chaves e política de assinatura
├── docs/                         # documentação
│   ├── SIGNING.md
│   ├── instalacao-manual-bootc-to-filesystem.md
│   ├── instalador-anaconda-gtk.md
│   ├── instalador-anaconda-webui.md
│   ├── ostree-comandos.md
│   └── rpm-ostree.md
└── .github/workflows/            # build automático
```

| Arquivo | Função |
|---|---|
| `Containerfile` | Instruções de build da imagem (instalação de pacotes e drivers) |
| `config/packages/pacotes_desktop` | Lista de pacotes relacionados à interface gráfica (niri, Umbriel, Noctalia, Atrium e afins) |
| `config/packages/pacotes_necessarios` | Lista de pacotes essenciais ao sistema, acrescida de pacotes de escolha pessoal |
| `.github/workflows` | Arquivo `.yml` responsável pelo build automático via GitHub Actions |
| `config/yum.repos.d/fernando-debian-atrium.repo` | Repositório COPR do Atrium |
| `config/yum.repos.d/fernando-debian-umbriel.repo` | Repositório COPR do Umbriel |
| `config/sysusers.d/zz-atrium-groups.conf` | Adiciona `atriumdm` aos grupos `video`, `render` e `input` |
| `config/systemd/systemd-sysusers.service.d/10-bootc.conf` | Força o `systemd-sysusers` no boot para criar o usuário `atriumdm` e os grupos base |
| `config/tmpfiles.d/99-display-manager.conf` | Aponta `display-manager.service` para o `atrium.service` |
| `config/umbriel/config.toml` | Config padrão do Umbriel em `/etc/xdg/umbriel/config.toml` (autostart do Noctalia/CopyQ e teclado `br`) |
| `config/skel/.config/niri/config.kdl` | Config do niri para novos usuários (cópia do config da home; destino `~/.config/niri/config.kdl`) |
| `config/skel/.config/kitty/kitty.conf` | Config do kitty para novos usuários (cópia do config da home) |
| `config/skel/.config/kitty/current-theme.conf` | Tema atual do kitty para novos usuários |
| `config/nvidia/10-nvidia-args.toml` | Kargs do bootc: blacklist de `nouveau`/`nova_core`, keymap e compressão |
| `config/nvidia/50-niri-application-profile.json` | Perfil do driver que limita o pool de buffers do niri e evita ~1 GB de VRAM |
| `config/nvidia/nvidia_packages` | Pacotes do driver NVIDIA instalados na imagem final |
| `config/systemd/post-install.service` | Instala os Flatpaks iniciais; executado pelo timer após o graphical.target |
| `config/systemd/post-install.timer` | Dispara a instalação dos Flatpaks 10 segundos após o graphical.target |
| `config/system/vconsole.conf` | Configuração do TTY para pt-BR |
| `config/system/locale.conf` | Configuração de localidade do sistema para pt-BR |
| `config/system/zram-generator.conf` | Configura o zram com tamanho igual ao da RAM, usando o algoritmo de compressão zstd |
| `config/flatpak/flatpaks.preinstall` | Lista de Flatpaks instalados no primeiro boot |
| `security/policy.json` | Política que exige assinatura da imagem para atualizações |
| `security/registries.d/ghcr.yaml` | Descoberta das assinaturas cosign no GHCR |
| `security/cosign.pub` | Chave pública usada para verificar a assinatura da imagem |
| `security/keys/RPM-GPG-KEY-slaanesh` | Chave pública do repositório negativo17 |
| `security/keys/RPM-GPG-KEY-copr-atrium` | Chave pública do COPR do Atrium |
| `security/keys/RPM-GPG-KEY-copr-umbriel` | Chave pública do COPR do Umbriel |
| `docs/` | Guias de instalação, assinatura, OSTree e rpm-ostree (veja a seção [Documentação](#documentação)) |

## Documentação

Os guias detalhados ficam em [`docs/`](docs/). Eles complementam este README
com instruções passo a passo, explicações e solução de problemas.

| Documento | Conteúdo |
| --- | --- |
| [`docs/SIGNING.md`](docs/SIGNING.md) | Assinatura da imagem com cosign, configuração dos secrets no GitHub Actions, verificação no sistema instalado e troca de chave no futuro. |
| [`docs/instalacao-manual-bootc-to-filesystem.md`](docs/instalacao-manual-bootc-to-filesystem.md) | Instalação manual em disco com BTRFS, subvolumes `root`/`home`, `bootc install to-filesystem`, ajuste de `fstab` e primeiro boot. |
| [`docs/instalador-anaconda-webui.md`](docs/instalador-anaconda-webui.md) | Como gerar uma ISO live com o instalador Anaconda WebUI (Cockpit/Wayland) usando `image-builder` e `bootc-generic-iso`. |
| [`docs/instalador-anaconda-gtk.md`](docs/instalador-anaconda-gtk.md) | Como gerar uma ISO live com o instalador Anaconda GTK (legado), incluindo o `Containerfile` comentado e o build da ISO. |
| [`docs/ostree-comandos.md`](docs/ostree-comandos.md) | Referência de comandos `ostree admin`: implantações, pin, limpeza, unlock e comparação com os comandos `bootc`. |
| [`docs/rpm-ostree.md`](docs/rpm-ostree.md) | Referência de `rpm-ostree`: reset, overrides, kargs, apply-live, rebase, pin e por que evitar camadas locais em sistemas bootc. |
| [`docs/reprodutibilidade-e-updates.md`](docs/reprodutibilidade-e-updates.md) | Por que o `bootc upgrade` baixa centenas de MB sem mudança de pacotes, como diagnosticar as camadas e como aplicar build reprodutível (dracut, akmods, `SOURCE_DATE_EPOCH`, dnf5) em outras imagens. |

> [!TIP]
> Se você quer apenas instalar o sistema com o menor esforço, comece pela ISO
> (seção [Criação de ISO de instalação](#criação-de-iso-de-instalação)). O guia
> de instalação manual é para layouts de disco personalizados ou automação.

## Ciclo de Atualização

A imagem é reconstruída automaticamente todos os dias às 01h16 (horário de Brasília).

### Atualização manual

```bash
# Verificar se há nova imagem disponível
sudo bootc upgrade --check

# Aplicar a atualização
sudo bootc upgrade

# Após reiniciar, verificar o que mudou
rpm-ostree db diff

# Reiniciar para ativar a nova imagem
sudo reboot
```

Para comandos avançados de inspeção, rollback e limpeza de implantações, veja
[`docs/ostree-comandos.md`](docs/ostree-comandos.md) e
[`docs/rpm-ostree.md`](docs/rpm-ostree.md).

## Reprodutibilidade do build

Para evitar que o `bootc upgrade` baixe centenas de MB mesmo quando nenhum
pacote mudou, o build aplica três mecanismos:

- **`SOURCE_DATE_EPOCH` fixo** (`--build-arg SOURCE_DATE_EPOCH=...`): estabiliza
  o `installtime`/transaction ID do rpmdb e a compilação do akmods.
- **`dracut --reproducible`**: regenera o initramfs de forma determinística.
- **Cache do akmods**: o workflow restaura `/var/cache/akmods` e o `akmods` roda
  sem `--force`, reaproveitando o kmod NVIDIA do mesmo kernel/driver.

## NVIDIA e o login pelo Atrium

O `nvidia-kmod-common` do Negativo17 instala
`/usr/lib/dracut/dracut.conf.d/99-nvidia.conf`, que mantém os módulos NVIDIA
fora do initramfs por padrão.

A imagem **não** força esses módulos no initramfs. O Atrium inicia o greeter em
Wayland depois do `switch_root`, quando o `nvidia-drm` já carregou; por isso os
módulos não precisam estar no initramfs. Isso deixa o initramfs bem menor e
reduz o download dos upgrades.

Os kargs do bootc em
[`config/nvidia/10-nvidia-args.toml`](config/nvidia/10-nvidia-args.toml)
mantêm apenas o blacklist do `nouveau`/`nova_core` (além de `vconsole.keymap`
e `rootflags`). O `nvidia-drm` usa os padrões do driver, que já habilitam
`modeset`/`fbdev`.

Além disso, `config/nvidia/50-niri-application-profile.json` é instalado em
`/etc/nvidia/nvidia-application-profiles-rc.d/` com o ajuste recomendado pela
documentação do niri para NVIDIA (`GLVidHeapReuseRatio = 0`), que evita o
compositor acumular cerca de 1 GB de VRAM.

## Atrium e Umbriel

O gerenciador de login é o **Atrium**, instalado do COPR
[`fernando-debian/atrium`](https://copr.fedorainfracloud.org/coprs/fernando-debian/atrium/).
O daemon roda em `atrium.service`, o greeter GTK4 abre em Wayland dentro do
`cage` e as sessões são descobertas em `/usr/share/wayland-sessions`:

- **Niri** (sessão padrão do projeto) e **Umbriel** aparecem no seletor do
  greeter.
- O **Umbriel** vem do COPR
  [`fernando-debian/umbriel`](https://copr.fedorainfracloud.org/coprs/fernando-debian/umbriel/)
  e usa a configuração padrão `config/umbriel/config.toml` instalada em
  `/etc/xdg/umbriel/config.toml` (autostart do Noctalia/CopyQ e teclado `br`);
  o usuário pode sobrescrever em `~/.config/umbriel/config.toml`.
- O PAM do Atrium recebe `pam_oo7.so` em `auth` e `session` para desbloquear o
  keyring no login, como o SDDM fazia.
- No build, o `Containerfile` instala a política SELinux `atrium-local` e os
  contextos `xdm_exec_t`/`xdm_var_lib_t` usados pelo Atrium no Fedora.

### Usuário e grupos no bootc

O `/etc` do bootc é local e o `systemd-sysusers.service` padrão é pulado quando
`ConditionNeedsUpdate=/etc` não é atendida. A imagem instala
`config/systemd/systemd-sysusers.service.d/10-bootc.conf`, que limpa essas
condições e faz o serviço rodar a cada boot. Assim o usuário `atriumdm`, os
grupos base (`video`, `render`, `input`) e os grupos do greeter são criados no
`/etc` da instalação.

`config/sysusers.d/zz-atrium-groups.conf` adiciona o `atriumdm` aos grupos
`video`, `render` e `input`.

`config/tmpfiles.d/99-display-manager.conf` garante que
`/etc/systemd/system/display-manager.service` aponte para o `atrium.service`,
mesmo em instalações que ainda tinham o symlink antigo do SDDM/greetd.

Para trocar uma instalação existente:

```bash
sudo systemctl enable --force atrium.service
sudo reboot
```

O antigo `ly`, o greetd, o Noctalia Greeter e o SDDM não fazem parte da imagem.

## Comandos de Manutenção

```bash
# Ver a versão atual da imagem
bootc status

# Reverter para a imagem anterior
sudo bootc rollback

# Migrar para esta imagem (primeira utilização)
sudo bootc switch ghcr.io/ferlinuxdebian/bootc-niri-noctalia:latest
```

## Segurança e assinatura

A imagem é assinada com cosign no GitHub Actions e o sistema instalado verifica
a assinatura antes de aplicar atualizações. As chaves e políticas ficam em
`security/` e o passo a passo está em [`docs/SIGNING.md`](docs/SIGNING.md).

## Criação de ISO de instalação

A ISO de instalação é gerada pelo repositório
[anaconda-webui-bootc-installer](https://github.com/Ferlinuxdebian/anaconda-webui-bootc-installer),
que usa o Anaconda WebUI para instalar esta imagem em disco via `bootc`.

```bash
git clone https://github.com/Ferlinuxdebian/anaconda-webui-bootc-installer.git
cd anaconda-webui-bootc-installer

# Gera a ISO a partir da imagem assinada publicada no GHCR
sudo just build ghcr.io/ferlinuxdebian/bootc-niri-noctalia:latest
sudo just create-iso
```

Ao término, a ISO estará disponível no diretório atual.

Se preferir gerar a ISO manualmente com o `image-builder`, os guias completos
estão em:

- [`docs/instalador-anaconda-webui.md`](docs/instalador-anaconda-webui.md) —
  instalador novo, baseado em Cockpit/Wayland (recomendado).
- [`docs/instalador-anaconda-gtk.md`](docs/instalador-anaconda-gtk.md) —
  instalador GTK legado.

Para instalar sem ISO, com um layout de disco personalizado, use
[`docs/instalacao-manual-bootc-to-filesystem.md`](docs/instalacao-manual-bootc-to-filesystem.md).
