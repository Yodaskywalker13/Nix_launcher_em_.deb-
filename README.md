# NixLauncher (.deb)

Port do **\*NIX Launcher for Minecraft** — o launcher não oficial do Minecraft Bedrock
para Linux — do **Flatpak oficial do Flathub** (`io.mrarm.mcpelauncher`) para um
**pacote Debian nativo (`.deb`)**.

O .deb é gerado **a partir do Flatpak instalado**, e não de um AppImage ou de um
build caseiro: os diretórios `files/` do app e do runtime `org.kde.Platform` (além da
extensão GL) são copiados e realocados para `/opt/nixlauncher`, preservando os
montantes `/app` e `/usr` esperados pelo sandbox. Um wrapper em `/usr/bin` recria as
variáveis de ambiente do Flatpak e executa o binário oficial.

> Projeto não oficial. Não é afiliado a Mojang, Microsoft, Google ou ao projeto
> minecraft-linux. Para jogar é necessário possuir o Minecraft Bedrock Edition
> comprado na Google Play Store.

## Origem dos arquivos

| Flatpak (Flathub) | Destino no `.deb` |
| --- | --- |
| `app/io.mrarm.mcpelauncher/x86_64/stable/files/` | `/opt/nixlauncher/app/` |
| `runtime/org.kde.Platform/x86_64/6.10/files/` | `/opt/nixlauncher/usr/` |
| `runtime/org.freedesktop.Platform.GL.default/files/` | `/opt/nixlauncher/usr/` |
| desktop file + ícone oficiais | `/usr/share/applications/`, `/usr/share/icons/` |
| wrapper | `/usr/bin/nixlauncher` |

A versão do pacote acompanha a versão do Flatpak (atualmente `v1.8.5`).

## Requisitos

- Debian 12+ ou Ubuntu 22.04+ em `amd64`;
- `flatpak` com o remoto `flathub` configurado;
- `bash`, `coreutils`, `dpkg-dev`, `fakeroot`, `gzip`, `file`, `patchelf`;
- espaço em disco: o sandbox descomprimido ocupa ~1,7 GB e o `.deb` fica na casa
  dos centenas de MB.

## Gerando o `.deb`

```bash
git clone https://github.com/Yodaskywalker13/Nix_launcher_em_.deb-.git
cd Nix_launcher_em_.deb-
./scripts/build-deb.sh
```

O script:

1. instala `io.mrarm.mcpelauncher` com `flatpak --user install -y flathub ...`
   caso ele ainda não esteja presente (use `FLATPAK_INSTALL_FLAGS="--system"` se
   tiver sudo);
2. lê o `runtime=` do `metadata` do próprio app para localizar o runtime;
3. grava os caminhos em `build/flatpak-sources.env` e copia `files/` do app,
   do runtime e da extensão GL para a árvore de instalação;
4. ajusta cada executável com `patchelf` para usar o **loader e as bibliotecas
   do próprio runtime** (interpreter + RPATH), em vez de `LD_LIBRARY_PATH`;
5. aplica o desktop file e o ícone oficiais, gera `DEBIAN/control` e `md5sums`;
6. chama `dpkg-deb --build` e escreve o resultado em `dist/`.

> O passo 4 é essencial: o runtime do Flatpak traz a própria `glibc`/loader.
> Executá-lo pelo loader do sistema (como fazia o wrapper antigo) mistura as
> duas libcs e o processo morre com `SIGSEGV`.

Também é possível usar o empacotamento Debian clássico:

```bash
fakeroot dpkg-buildpackage -us -uc -b
# o .deb aparece no diretório pai
```

## Instalando e executando

```bash
sudo apt install ./dist/nixlauncher_*.deb
nixlauncher
```

O comando também aparece no menu de aplicativos como **Minecraft Bedrock Launcher**.
Para desinstalar: `sudo apt remove nixlauncher`.

> Os `.deb` não são versionados no Git por causa do limite de tamanho do GitHub.
> Use o GitHub Releases (ou o workflow `.github/workflows/build-deb.yml`) para
> publicar o artefato.

## Como isso difere do Flatpak

- **Sem `flatpak run`:** o runtime é instalado como arquivos comuns do sistema;
- **Sem sandbox:** o launcher acessa `~/.local/share/mcpelauncher` diretamente;
- **Atualizações:** via `apt` (ou regenerando o pacote), em vez de `flatpak update`;
- **Conteúdo:** idêntico ao Flatpak oficial, apenas realocado para `/opt`.

## Solução de problemas

- **"runtime Flatpak não encontrado"** — reinstale o `.deb`; é preciso ter
  `/opt/nixlauncher/app` e `/opt/nixlauncher/usr`.
- **Erro de licença ao entrar** — é necessário ter comprado o jogo na Google Play
  Store e usar a conta Microsoft associada.
- **Não abre com Wayland** — tente `QT_QPA_PLATFORM=xcb nixlauncher`.
- **Segfault ao abrir (versões antigas)** — corrigido na 1.8.5-2: o pacote agora
  usa o loader do runtime via `patchelf`. Reinstale o `.deb` dessa versão.
- **Renderização por software (Mesa)** — `LIBGL_ALWAYS_SOFTWARE=1 nixlauncher`.
- **Quer outra versão** — mude `FLATPAK_APP_ID`/o remoto ou atualize o Flatpak
  (`flatpak --user update io.mrarm.mcpelauncher`) antes de rodar o script.

## Licença

[GPL-3.0-or-later](LICENSE). Os arquivos do mcpelauncher e do runtime KDE são
redistribuídos sob suas respectivas licenças; nenhum arquivo do jogo Minecraft é
incluído.
