# Fedora Bootc Imagem Personalizada

Este repositório contém a definição da imagem de sistema operacional baseada em **Fedora 45**, construída com `bootc`. O sistema é imutável, voltado para uso desktop com suporte a drivers Nvidia, compositor **niri** e shell **Noctalia**, com o gerenciador de login **greetd** usando o **Noctalia Greeter**.

Além do `bootc`, a imagem utiliza o `bootc-base-imagectl` na etapa de rechunk do build para otimizar o processo de atualização, dividindo a imagem em camadas adicionais e reduzindo o volume de dados transferidos a cada update do bootc.

Para preservar esse reaproveitamento, o `Containerfile` evita `dnf upgrade` completo na imagem final: as atualizações de pacotes vêm da tag flutuante `fedora-bootc:45` e apenas o kernel é atualizado, para manter o módulo akmods da NVIDIA alinhado ao kernel do estágio de build.

## Arquitetura do Projeto

- **Base:** [fedora-bootc](https://quay.io/repository/fedora/fedora-bootc) (Imagem OCI inicializável Oficial do projeto Fedora)
- **Interface:** niri (Wayland) + Noctalia Shell; login via greetd + Noctalia Greeter em `tty2`
- **Drivers:** Nvidia via repositório Negativo17, incluídos na imagem; os módulos carregam depois do `switch_root` (não vão no initramfs)
- **Automação:** GitHub Actions com build diário às 01h16 (horário de Brasília)

## Estrutura de Arquivos

```text
.
├── Containerfile                 # build da imagem
├── config/
│   ├── nvidia/                   # driver NVIDIA (kargs, perfil e pacotes)
│   ├── packages/                 # listas de pacotes do sistema e do desktop
│   ├── greetd/                   # configuração do greetd (VT 2)
│   ├── noctalia-greeter/         # greeter.toml padrão do Noctalia Greeter
│   ├── skel/                     # configs de niri/kitty/script para novos usuários
│   ├── tmpfiles.d/               # materializa o greeter.toml em /var no boot
│   ├── yum.repos.d/              # Copr do noctalia-greeter
│   ├── system/                   # locale, vconsole e zram
│   ├── systemd/                  # unidades systemd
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
| `config/packages/pacotes_desktop` | Lista de pacotes relacionados à interface gráfica (niri, Noctalia, greetd e afins) |
| `config/packages/pacotes_necessarios` | Lista de pacotes essenciais ao sistema, acrescida de pacotes de escolha pessoal |
| `.github/workflows` | Arquivo `.yml` responsável pelo build automático via GitHub Actions |
| `config/greetd/greetd.toml` | Configuração do greetd: VT 2 e `noctalia-greeter-session` como sessão padrão |
| `config/noctalia-greeter/greeter.toml` | Padrão do Noctalia Greeter (sessão Niri, teclado `br` e relógio; aparência via Sync do Noctalia) |
| `config/tmpfiles.d/99-noctalia-greeter-config.conf` | Materializa o `greeter.toml` em `/var/lib/noctalia-greeter` no primeiro boot |
| `config/yum.repos.d/fernando-debian-noctalia-greeter.repo` | Copr do `noctalia-greeter` |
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

## NVIDIA e o login pelo greetd/Noctalia Greeter

O `nvidia-kmod-common` do Negativo17 instala
`/usr/lib/dracut/dracut.conf.d/99-nvidia.conf`, que mantém os módulos NVIDIA
fora do initramfs por padrão.

A imagem **não** força esses módulos no initramfs. O `greetd` inicia o
Noctalia Greeter (compositor Wayland próprio) depois do `switch_root`, quando o
`nvidia-drm` já carregou; por isso os módulos não precisam estar no initramfs.
Isso deixa o initramfs bem menor e reduz o download dos upgrades.

Os kargs do bootc em
[`config/nvidia/10-nvidia-args.toml`](config/nvidia/10-nvidia-args.toml)
mantêm apenas o blacklist do `nouveau`/`nova_core` (além de `vconsole.keymap`
e `rootflags`). O `nvidia-drm` usa os padrões do driver, que já habilitam
`modeset`/`fbdev`.

Além disso, `config/nvidia/50-niri-application-profile.json` é instalado em
`/etc/nvidia/nvidia-application-profiles-rc.d/` com o ajuste recomendado pela
documentação do niri para NVIDIA (`GLVidHeapReuseRatio = 0`), que evita o
compositor acumular cerca de 1 GB de VRAM.

## Aparência do Noctalia Greeter

O `greeter.toml` da imagem **não** fixa paleta nem wallpaper. A aparência é
sincronizada do Noctalia Shell para o greeter:

1. No Noctalia: **Settings → Security → Noctalia Greeter → Sync Now**.
2. Opcional: ative **Auto-Sync Greeter** para sincronizar quando o wallpaper,
   a paleta, o tema ou a fonte mudarem.

O sync grava `sync.toml` e os wallpapers em `/var/lib/noctalia-greeter/`; o
`greeter.toml` só define sessão, teclado e relógio. O helper
`noctalia-greeter-apply-appearance` e a ação Polkit vêm no pacote
`noctalia-greeter`; o agente Polkit do Noctalia já está habilitado na imagem.

Se quiser sync sem prompt de senha:

```bash
sudo noctalia-greeter passwordless-sync enable fernando
```

(ou mantenha o prompt normal).

Em instalações já existentes, o `/var` é local da máquina e **não** é
atualizado pela imagem. Se o `/var/lib/noctalia-greeter/greeter.toml` foi criado
por uma imagem antiga que fixava `[appearance] scheme = "Noctalia"` e wallpaper,
ele continua vencendo o `sync.toml` e o tema sincronizado não aparece (o
seletor de tema do greeter também não “gruda”, porque o `greeter.toml` manda).
O tmpfiles usa `C`, que só cria o arquivo se ele ainda não existir. Para
recriá-lo a partir do modelo atual:

```bash
sudo cp -a /var/lib/noctalia-greeter/greeter.toml \
  /var/lib/noctalia-greeter/greeter.toml.bak
sudo rm /var/lib/noctalia-greeter/greeter.toml
sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/99-noctalia-greeter-config.conf
sudo cat /var/lib/noctalia-greeter/greeter.toml
```

Depois faça **Sync Now** novamente e saia/entre (ou reinicie o greetd). A
aparência sincronizada passa a valer porque o novo `greeter.toml` não fixa mais
paleta/wallpaper.

## SELinux e o login

O `greetd` do Fedora depende de `greetd-selinux` (quando
`selinux-policy-targeted` está instalado), então o domínio `greetd_t` e as
transições vêm da própria distro. A imagem não instala política SELinux
customizada para o greeter.

O estado do greeter em `/var/lib/noctalia-greeter` é rotulado como
`xdm_var_lib_t` (como `/var/lib/gdm`) via `semanage fcontext` + `tmpfiles Z`.
O greeter roda no domínio `xdm_t`; sem esse rótulo ele não consegue
criar/remover o `sync.toml` e o tema escolhido não persiste (AVC
`unlink sync.toml`).

O `semanage fcontext` do `Containerfile` **não escreve no `/var`**: ele grava a
regra em `/etc/selinux/targeted/contexts/files/file_contexts.local`, que faz
parte da imagem. Quem aplica o rótulo no `/var` do disco é a linha `Z` do
tmpfiles (`/usr/lib/tmpfiles.d/99-noctalia-greeter-config.conf`), executada a
cada boot. Para conferir na instalação atual:

```bash
ls -Zd /var/lib/noctalia-greeter     # deve mostrar xdm_var_lib_t
sudo grep noctalia /etc/selinux/targeted/contexts/files/file_contexts.local
```

Se o greeter não iniciar ou o tema não persistir, confira:

```bash
systemctl status greetd
sudo ausearch -m avc -ts recent
```

Para corrigir uma instalação existente:

```bash
sudo semanage fcontext -a -t xdm_var_lib_t '/var/lib/noctalia-greeter(/.*)?' || \
  sudo semanage fcontext -m -t xdm_var_lib_t '/var/lib/noctalia-greeter(/.*)?'
sudo restorecon -R -v /var/lib/noctalia-greeter
```

Depois saia e entre novamente (ou reinicie) para o greeter recriar o
`sync.toml` com o rótulo correto.

### Grupos do greetd e inicialização dos monitores

O greeter roda como o usuário `greetd` e precisa abrir os dispositivos DRM e de
entrada. Os grupos `video`, `render` e `input` são adicionados pelo pacote
`noctalia-greeter` do Copr, via
`/usr/lib/sysusers.d/zz-noctalia-greeter.conf` (entrada `m greetd ...`). Isso
cobre instalações já existentes, cujo `/etc/group` não recebe o `usermod` feito
no build da imagem; o `usermod` do Containerfile continua valendo para
instalações novas.

Como o `systemd-sysusers.service` é pulado no bootc quando o `/etc` não precisa
de atualização, a imagem instala `config/systemd/greetd-groups.service`, que
executa o arquivo do pacote a cada boot, antes do `greetd`.

Além disso, `config/systemd/greetd.service.d/10-nvidia.conf` (na imagem) faz o
`greetd` subir depois do `nvidia-persistenced`/`nvidia-powerd` e esperar o
`udevadm wait` terminar de inicializar `/dev/dri/card1`. Sem isso, o compositor
do greeter pode tentar abrir o DRM enquanto o udev ainda o rotula como
`xserver_misc_device_t`, levando um AVC do `systemd-logind` e entrando em
“retry” sem GPU — o que atrasa a inicialização dos monitores no boot.

### Modo de vídeo do greeter

Por padrão o greeter usa o modo EDID preferido de cada monitor. No seu
`HDMI-A-1` o preferido é 60 Hz, mas o niri usa 75 Hz; a troca de modo no login
pode atrasar a saída de vídeo. O `greeter.toml` da imagem já define:

```toml
[output]
refresh_rate = "HDMI-A-1:75; DP-1:60"
```

Em instalações existentes, o `/var/lib/noctalia-greeter/greeter.toml` precisa
receber essa seção; o tmpfiles `C` não sobrescreve o arquivo existente. Depois
de alterar, saia/entre ou reinicie para o greeter usar o modo novo.

O antigo módulo `ly` e o ajuste de `session_log` foram removidos junto com o
`ly`; o Noctalia Greeter usa o PAM do greetd, que já inclui `pam_oo7` para o
keyring. Não restam unidades nem arquivos do `ly` em `/etc` (verificado:
`/etc/ly`, `ly@tty2.service`, PAM e symlinks do display-manager).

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
