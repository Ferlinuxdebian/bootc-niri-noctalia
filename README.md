# Fedora Bootc Imagem Personalizada

Este repositório contém a definição da imagem de sistema operacional baseada em **Fedora 45**, construída com `bootc`. O sistema é imutável, voltado para uso desktop com suporte a drivers Nvidia, compositor **niri** e shell **Noctalia**, com o gerenciador de login **ly**.

Além do `bootc`, a imagem utiliza o `bootc-base-imagectl` na etapa de rechunk do build para otimizar o processo de atualização, dividindo a imagem em camadas adicionais e reduzindo o volume de dados transferidos a cada update do bootc.

Para preservar esse reaproveitamento, o `Containerfile` evita `dnf upgrade` completo na imagem final: as atualizações de pacotes vêm da tag flutuante `fedora-bootc:45` e apenas o kernel é atualizado, para manter o módulo akmods da NVIDIA alinhado ao kernel do estágio de build.

## Arquitetura do Projeto

- **Base:** [fedora-bootc](https://quay.io/repository/fedora/fedora-bootc) (Imagem OCI inicializável Oficial do projeto Fedora)
- **Interface:** niri (Wayland) + Noctalia Shell; login via ly em `tty2`
- **Drivers:** Nvidia via repositório Negativo17, incluídos na imagem e no initramfs
- **Automação:** GitHub Actions com build diário às 01h16 (horário de Brasília)

## Estrutura de Arquivos

```text
.
├── Containerfile                 # build da imagem
├── config/
│   ├── nvidia/                   # driver NVIDIA (kargs, initramfs, perfil e pacotes)
│   ├── packages/                 # listas de pacotes do sistema e do desktop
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
| `config/packages/pacotes_desktop` | Lista de pacotes relacionados à interface gráfica (niri, Noctalia, ly e afins) |
| `config/packages/pacotes_necessarios` | Lista de pacotes essenciais ao sistema, acrescida de pacotes de escolha pessoal |
| `.github/workflows` | Arquivo `.yml` responsável pelo build automático via GitHub Actions |
| `config/nvidia/10-nvidia-args.toml` | Kargs do bootc: blacklist de `nouveau`/`nova_core` e KMS (`nvidia-drm`) para o console e o ly |
| `config/nvidia/nvidia-dracut-initramfs.conf` | Reinsere os módulos NVIDIA no initramfs (o pacote da NVIDIA os omite por padrão) |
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

## NVIDIA no initramfs e o login pelo ly

O `nvidia-kmod-common` do Negativo17 instala
`/usr/lib/dracut/dracut.conf.d/99-nvidia.conf` com:

```text
omit_drivers+=" nvidia nvidia_drm nvidia_modeset nvidia_peermem nvidia_uvm "
```

Ou seja, **por padrão o driver fica fora do initramfs**. Isso é aceitável em
servidores, mas aqui o `ly` é um greeter TUI rodando no console virtual: o boot
ficaria no `simpledrm`/`efifb` e a troca para o `nvidia-drm` no meio do caminho
deixa a tela preta, tremendo ou corrompida.

A imagem corrige isso com
[`config/nvidia/nvidia-dracut-initramfs.conf`](config/nvidia/nvidia-dracut-initramfs.conf),
instalado em `/etc/dracut.conf.d/90-nvidia-initramfs.conf`. O dracut remove de
`omit_drivers` qualquer módulo listado em `force_drivers`, então o KMS da NVIDIA
passa a carregar ainda no initramfs (via `rd.driver.pre`) e o console do `ly`
já nasce no framebuffer correto.

Os kargs do bootc em
[`config/nvidia/10-nvidia-args.toml`](config/nvidia/10-nvidia-args.toml)
complementam a configuração:

- `nvidia-drm.modeset=1`: habilita KMS (também definido em
  `/etc/modprobe.d/nvidia-modeset.conf`);
- `nvidia-drm.fbdev=1`: fornece o console virtual usado pelo greeter TUI do
  `ly`, evitando que o `simpledrm` permaneça com o framebuffer;
- `rd.driver.blacklist=nouveau,nova_core` e `modprobe.blacklist=nouveau,nova_core`:
  impedem o `nouveau`/`nova` de disputar a GPU.

O build valida duas coisas antes de terminar: que existe `nvidia.ko` para o
kernel instalado (evita imagem com kmod de outro kernel) e que o initramfs
gerado contém os módulos `nvidia*.ko` (quando `lsinitrd` está disponível).

Além disso, `config/nvidia/50-niri-application-profile.json` é instalado em
`/etc/nvidia/nvidia-application-profiles-rc.d/` com o ajuste recomendado pela
documentação do niri para NVIDIA (`GLVidHeapReuseRatio = 0`), que evita o
compositor acumular cerca de 1 GB de VRAM.

## SELinux e o login do ly

O `ly` precisa rodar no domínio `xdm_t` para conseguir ler `/etc/shadow` via
PAM. O pacote `ly-selinux` fornece o módulo e o contexto `xdm_exec_t` para
`/usr/bin/ly`, e a imagem valida no build que o módulo `ly` existe no store.

O problema clássico é o instalador relabelar `/usr/bin/ly` como `bin_t`. Aí o
`agetty` (em `getty_t`) executa o ly sem a transição para `xdm_t`, e o PAM nega
a senha correta sob enforcing. **Não force `xdm_t` no `ly@.service`**: o
processo principal do serviço é o `agetty`, rotulado `getty_exec_t`, e `xdm_t`
não tem permissão de executar `getty_exec_t` — o serviço falha com
`status=203/EXEC`. O correto é garantir o rótulo do binário:

```bash
ls -Z /usr/bin/ly          # deve mostrar xdm_exec_t
```

Se estiver `bin_t`/`unlabeled_t`, relabele no sistema instalado:

```bash
sudo semodule -i /usr/share/selinux/packages/targeted/ly.pp   # se faltar o módulo
sudo bootc usroverlay
sudo restorecon -v /usr/bin/ly
sudo systemctl restart ly@tty2.service
```

O `bootc usroverlay` é transitório. Para ficar permanente, um novo deployment
(`sudo bootc upgrade`) é relabelado com a política do sistema, que já inclui o
`ly`; instalações novas devem usar uma ISO gerada a partir da imagem atual.

O build também desativa o log de sessão do ly (`session_log = null`). O ly grava
`~/.local/state/ly-session.log` enquanto o processo pai ainda está em `xdm_t`, e
a política do Fedora nega `write` em `user_home_t`; sem isso o login autentica e
a sessão é fechada logo em seguida (AVC em `ly-session.log`).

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
