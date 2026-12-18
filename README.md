# dotfiles

macOS와 Ubuntu, Debian, Rocky Linux에서 사용하는 개발 환경 설정.

## 설치

두 OS 모두 Homebrew로 CLI를 설치합니다. Linux에서는 Homebrew가 없으면 설치하고,
macOS에서는 [Homebrew](https://brew.sh/)를 먼저 준비합니다.
설치 스크립트는 일반 사용자로 실행하세요. `--dry`는 패키지 설치와 파일 변경을 미리 보여줍니다.

### 기본 설치 범위

| 용도 | 파일 | Linux 기본 | macOS 기본 |
|---|---|---|---|
| 공통 CLI (`common`) | `Brewfile` | 포함 | 포함 |
| macOS CLI | `brewfiles/Brewfile.macos` | 제외 | 포함 |
| Go, gopls, PowerShell, wimlib (`dev`) | `brewfiles/Brewfile.dev` | 포함 | 포함 |
| AWS, Kubernetes, Ansible, Terraform 등 (`infra`) | `brewfiles/Brewfile.infra` | 포함 | 포함 |
| 로컬 LLM (`ai`) | `brewfiles/Brewfile.ai` | 선택 | 포함 |
| 조판·문서·출판 (`docs`) | `brewfiles/Brewfile.docs` | 선택 | 포함 |
| macOS 앱·폰트 및 Rex 외관 (`cask`) | `brewfiles/Brewfile.cask` | 제외 | 포함 |
| Quarto | `brewfiles/Brewfile.cask-docs` | 제외 | `docs`와 `cask` 동시 선택 시 |
| VS Code 확장과 설정 (`vscode`) | `brewfiles/Brewfile.vscode` | 제외 | VS Code가 있을 때만 |

공통 CLI에는 Git, Neovim, fzf, Oh My Posh, bat, eza, htop, jq, yq, tmux 등이 있습니다.
macOS에서는 추가로 시스템 관리용 CLI와 Homebrew Zsh를 설치합니다.
`cask` 그룹에는 기본 터미널로 사용하는 Rex(`rex-app`)가 포함됩니다.
`container`는 Apple Silicon과 macOS 26 이상에서만 포함합니다.

`--groups`는 **선택할 묶음 전체**를 쉼표로 지정합니다. 공통 CLI와 해당 OS의 필수 항목은
항상 포함합니다. 선택에서 뺀 도구나 기존 설정 파일을 삭제하지 않습니다.
Linux에 `cask`나 `vscode`를 지정하면 설치 전에 종료합니다.

```bash
./install_linux.sh --dry --groups dev,infra,docs
./install_linux.sh --groups dev,infra,docs  # 기본 구성에 문서 도구 추가
./install_linux.sh --groups common          # 공통 CLI만 설치
./install_macos.sh --groups dev,infra,cask  # AI, 문서, VS Code 제외
```

### curl로 설치

```bash
# macOS
curl -fsSL https://raw.githubusercontent.com/c1t1d0s7/dotfiles/main/install_macos.sh | bash -s -- --dry
curl -fsSL https://raw.githubusercontent.com/c1t1d0s7/dotfiles/main/install_macos.sh | bash

# Linux
curl -fsSL https://raw.githubusercontent.com/c1t1d0s7/dotfiles/main/install_linux.sh | bash -s -- --dry
curl -fsSL https://raw.githubusercontent.com/c1t1d0s7/dotfiles/main/install_linux.sh | bash
```

두 스크립트 모두 `main`을 임시 디렉터리에 받아 설정과 패키지를 적용합니다.
`bash -s -- --groups dev,infra`처럼 옵션을 넘길 수 있습니다.
파이프 뒤의 명령을 빼면 실행 전에 설치 스크립트를 확인할 수 있습니다.

### 로컬에서 설치

```bash
git clone https://github.com/c1t1d0s7/dotfiles.git
cd dotfiles

# macOS
./install_macos.sh --dry --packages
./install_macos.sh --packages

# Linux
./install_linux.sh --dry
./install_linux.sh
```

macOS에서 로컬로 `./install_macos.sh`만 실행하면 기존처럼 설정과 플러그인을 적용하고
패키지 설치 명령을 안내합니다. `--packages`나 `--groups`를 지정하면 패키지도 설치합니다.
Linux에서는 로컬과 curl 설치 모두 패키지를 설치합니다. 자동 설치는 `brew bundle install --no-upgrade`를
사용하므로 이미 설치된 항목의 일괄 업그레이드를 건너뜁니다.

### Linux 준비 사항

Ubuntu, Debian, Rocky Linux의 64비트 ARM 및 x86_64 환경을 대상으로 합니다.
`curl`로 설치할 때는 curl과 tar, 클론할 때는 git을 먼저 준비하세요.
APT 또는 DNF로 시스템 Zsh, Git, [Homebrew 빌드 도구](https://docs.brew.sh/Homebrew-on-Linux)
등 필요한 패키지만 준비한 뒤 [공식 설치 스크립트](https://github.com/Homebrew/install)로
Homebrew를 설치합니다. 기본 경로는 `/home/linuxbrew/.linuxbrew`입니다.
시스템 패키지 설치와 Homebrew 초기화 시 sudo 권한이 필요할 수 있습니다.

설치 마지막에 시스템 Zsh를 로그인 셸로 지정할지 묻습니다. 동의하면 `sudo chsh`를 실행하며
다음 로그인부터 적용됩니다. 비대화형 환경에서는 명령만 안내합니다.
프롬프트 아이콘을 보려면 SSH에 사용하는 터미널에 Nerd Font를 설정하세요.
기존 설치의 `~/.local/bin/oh-my-posh`가 남아 있으면 Homebrew보다 우선하므로
`type -a oh-my-posh`로 실행 경로를 확인하세요.

### 설정 경로와 백업

설치기는 설정 파일을 **복사**합니다. 아래의 `~/.config`는 기본 경로입니다.
`XDG_CONFIG_HOME`을 지정하면 Git 설정, Zsh 플러그인과 사용자 설정, Oh My Posh가
그 경로를 사용합니다. 설치할 때와 새 셸을 시작할 때 같은 절대 경로를 사용하세요.
`.zshenv`와 `.zshrc`는 홈에 두고, VS Code와 Rex는 macOS의 앱별 설정 위치를 사용합니다.

두 설치 스크립트가 공통으로 받아오는 것:

- **oh-my-zsh 본체** → `~/.oh-my-zsh`. `.zshrc`가 이걸 소싱하므로 없으면
  프롬프트·플러그인은 물론 `$ZSH_CUSTOM/*.zsh`의 alias까지 통째로 안 뜹니다.
- **zsh 플러그인 3개** → `~/.config/zsh/plugins/`

기존 Git 저장소는 `git pull --ff-only`로 갱신합니다. 같은 위치에 직접 만든 폴더가 있으면
새 복제본을 준비한 뒤 기존 폴더를 백업합니다. 복제에 실패하면 기존 폴더를 유지하고
나머지 설정을 진행한 뒤 종료 코드 1을 반환합니다.

두 OS 모두 공통 `Brewfile`에서 Oh My Posh를 설치하고 프롬프트 설정을
`~/.config/oh-my-posh/config.omp.json`으로 복사합니다.

백업이 필요하면 실행마다 `~/.dotfiles-backup/<날짜-시각>.<고유값>/`을 만들고
홈 디렉터리 기준으로 원래 경로를 보존합니다. 예를 들어 기존 Git 설정은 백업 디렉터리의
`.config/git/config`로 이동합니다. 홈 밖의 XDG 경로는 백업 디렉터리의 `xdg-config/` 아래에 보존합니다.

## 구조

`→`는 복사 대상입니다. 고친 뒤 macOS는 `./install_macos.sh`, Linux는
`./install_linux.sh`를 다시 실행해야 반영됩니다.

```
zsh/
├── zshenv                  → ~/.zshenv        PATH, EDITOR, LANG (모든 zsh)
├── zshrc                   → ~/.zshrc         OMZ 뼈대 (대화형 셸)
└── custom/*.zsh            → ~/.config/zsh/   $ZSH_CUSTOM, OMZ가 자동 소싱
    ├── 10-aliases.zsh
    └── 20-history.zsh
oh-my-posh/
└── config.omp.json         → ~/.config/oh-my-posh/config.omp.json
git/
├── gitconfig               → ~/.config/git/config
├── gitignore_global        → ~/.config/git/ignore
│   (설치 시 생성)           → ~/.config/git/identity (모드와 경로 규칙)
└── identity-work-guard     → ~/.config/git/identity-work-guard
rex/
├── settings.swift          macOS에서 Rex 외관 설정 및 백업
└── dracula.json            Dracula 색상표
vscode/                                                macOS에서 vscode 선택 및 앱 설치 시
├── settings.json           → ~/Library/Application Support/Code/User/settings.json
└── keybindings.json        → ~/Library/Application Support/Code/User/keybindings.json
Brewfile                                       공통 CLI
brewfiles/Brewfile.*                           OS·용도별 추가 패키지
install_macos.sh                               macOS 설치 진입점
install_linux.sh                               Ubuntu/Debian/Rocky 설치 진입점
install_common.sh                              공통 설치 로직
```

리포에 없고 설치 스크립트가 `~/.config/zsh` 아래에 직접 받는 것:

```
~/.config/zsh/
└── plugins/{zsh-autosuggestions,zsh-completions,zsh-syntax-highlighting}/
```

### Rex 설정 (macOS)

`cask`를 선택하면 설치된 Rex에 Dracula 다크 테마와 JetBrainsMono Nerd Font Mono 22pt,
패널 유리 효과와 간격을 적용합니다. 앱이 없으면 설정을 건너뜁니다. `--packages`로
설치할 때는 앱과 글꼴을 설치한 뒤 적용합니다. 실행 중인 Rex는 자동으로 종료하지 않습니다.

`rex/settings.swift`는 외관 항목만 읽고 바뀌는 값만 기록합니다. 같은 색상의 Dracula가 있으면
그 테마를 재사용하고 다른 테마는 유지합니다. 변경 전에 기존 외관 설정을
`~/.dotfiles-backup/rex-<고유값>/appearance.plist`에 백업합니다.
서버, 세션, 단축키와 `init.lua`는 건드리지 않습니다.

```bash
# Rex 외관만 확인하거나 적용 (Xcode Command Line Tools 필요)
swift rex/settings.swift --dry
swift rex/settings.swift --apply
```

### VS Code 설정 (macOS)

설치기는 `code` 명령 또는 `/Applications`, `~/Applications` 아래의 VS Code 앱을 찾습니다.
없으면 설정·단축키·확장을 모두 건너뜁니다. 앱 자체는 별도 파일로 설치할 수 있습니다.

```bash
brew bundle install --file=brewfiles/Brewfile.cask-vscode
./install_macos.sh --groups vscode
```

확장 목록은 `brewfiles/Brewfile.vscode`에서 관리합니다.

두 파일 모두 JSONC라 **주석을 써도 됩니다.** 설정 UI에서 값을 바꿔도 VS Code가 주석을
지우지 않습니다. 다만 UI로 새로 추가한 항목은 파일 **맨 끝에** 붙으므로, 리포로 되가져올 때
알맞은 구역으로 옮겨주는 편이 좋습니다.

**기본값과 같은 값은 넣지 않습니다.** 동작은 그대로면서 무엇을 일부러 바꿨는지만 가려집니다.
설정 UI에서 항목 왼쪽에 파란 줄이 없으면 기본값이고, 확장 설정은
`~/.vscode/extensions/<확장>/package.json`의 `default`로 확인합니다.

예외가 하나 있습니다. `yaml.disableSchemaDetection`은 **확장이 스스로 써넣는 값**입니다
(`redhat.vscode-yaml`이 `github.vscode-github-actions` 설치 여부에 따라 글롭을 넣고 뺍니다).
리포에서 빼면 VS Code가 다시 써넣어 `./install_macos.sh --dry`가 영영 `(differs)`로 뜨므로,
확장이 만드는 값 그대로 둡니다.

> 설정 파일을 VS Code 편집기에 열어둔 채 `./install_macos.sh`를 돌리면, 디스크가 바뀐 걸
> 감지해 편집기 내용이 갱신됩니다. 저장 안 한 수정이 있다면 먼저 정리하세요.

`snippets/`, `profiles/`, `globalStorage/` 등 나머지는 추적하지 않습니다 — 대부분 VS Code가
스스로 쓰는 상태 파일입니다. 스니펫을 관리하고 싶어지면 `install_common.sh`의 `FILES`에 줄을 더하세요.

### Git 신원 설정

macOS와 Linux 모두 패키지 설치 전에 Git 설정을 한 번에 입력합니다.
모드와 회사 경로를 선택하면 기존 설정에서 찾지 못한 이름과 이메일만 이어서 묻습니다.
설치 후반에는 추가 질문 없이 회사 디렉터리와 Git 설정 파일을 만듭니다.
`--git-only`는 입력을 마치는 즉시 설정을 적용합니다.
첫 설치의 기본값은 **`~/git/work/`**입니다. 여러 경로를 입력하면 각 경로 아래에서 같은 회사 신원을 사용합니다.

```text
Choose a Git identity setup.
  0) Skip (keep existing settings)
  1) Personal only (exclude work directories)
  2) Work only (in work directories)
  3) Both (work in selected directories, personal elsewhere)
  Choice [0]: 3
  Work directories (comma-separated) [~/git/work/]: ~/projects/work, ~/projects/archive
```

경로는 `~/` 또는 `/`로 시작하며 쉼표로 구분합니다. 경로 안의 공백은 그대로 입력합니다.
쉼표가 포함된 경로, 와일드카드, `..`는 사용할 수 없습니다. 심볼릭 링크는 실제 경로로 저장합니다.
`work`와 `both`는 신원 확인 후 없는 회사 경로와 상위 디렉터리를 만듭니다.
기존 파일이나 저장소는 옮기지 않으며 `git init`도 실행하지 않습니다.
`personal`과 `none`에서는 회사 디렉터리를 만들지 않고 `--dry`에서는 생성 계획만 표시합니다.
재설치 시 Enter를 누르면 저장된 경로를 유지합니다. `personal`에서도 개인 신원을 제외할 회사 경로를 지정하며 `none`은 질문을 건너뜁니다.

| 선택 | `--git-mode` | 회사 경로 | 그 밖의 경로 |
|---|---|---|---|
| 0. 건너뛰기 | `none` | 기존 설정 유지 | 기존 설정 유지 |
| 1. 개인만 | `personal` | 기본 커밋 차단 | 개인 |
| 2. 회사만 | `work` | 회사 | 기본 커밋 차단 |
| 3. 둘 다 | `both` | 회사 | 개인 |

`none`은 Git 설정·ignore·신원 파일을 수정하거나 백업하지 않습니다. Git 프로그램과
셸 플러그인 설치는 그대로 진행합니다. 이전 설정을 해제하는 옵션이 아니므로 기존 규칙은 계속 유효합니다.
다른 모드로 전환해도 사용하지 않는 신원 파일을 지우지 않습니다.

회사 경로 목록이 바뀌거나 기존 `identity`에 사용자 지정 규칙이 있으면 교체 여부를 한 번 더 묻습니다.
기존 Git 설정이 별도의 `include` 또는 `includeIf`로 다른 파일을 읽을 때도 확인합니다.
교체를 확인할 때 **Enter를 누르면 기존 규칙을 유지**합니다. 비대화형 설치에서도 명시적으로 교체를 지정하지 않으면 기존 규칙을 유지하고 새 회사 디렉터리를 만들지 않습니다.
새 규칙으로 바꾸면 `both` 모드에서 선택한 경로 밖의 회사 저장소에도 개인 신원이 적용됩니다.
저장소 위치를 먼저 확인하세요. `GIT_CONFIG_GLOBAL`이 지정된 경우에는 Git 설정을 건너뜁니다.

Git의 [디렉터리 조건](https://git-scm.com/docs/git-config#_conditional_includes)인
`includeIf "gitdir/i:…"`로 대소문자 구분 없이 저장소의 실제 Git 디렉터리를 검사합니다.
원격 주소, 포크 여부, SSH 키는 신원을 결정하지 않습니다. `both`에서 회사 저장소를
`~/tmp/`에 클론하면 **개인 신원**이 적용됩니다. 연결된 worktree는 주 저장소의 Git 디렉터리를 따릅니다.

- `~/.config/git/identity`에 선택한 모드와 경로 규칙을 생성합니다.
- `identity-personal`과 `identity-work`는 이름과 이메일을 저장하는 로컬 파일입니다.
- 회사 경로에서 `identity-work-guard`가 개인 기본값을 지우고, 회사 모드가 켜져 있을 때만
  `identity-work`를 읽습니다. `user.useConfigOnly`는 Git의 자동 추정을 막습니다.
- 저장소별 설정이나 환경변수로 이름과 이메일을 지정하면 해당 값이 우선합니다.
  설치기는 커밋 훅을 등록하지 않으며, 저장소에 직접 설정한 훅은 그대로 유지합니다.

### Git 설정 선택과 자동 설치

Enter는 표시된 기본값을 선택합니다. 이전 선택이 있으면 그 모드를 제안합니다.
처음에는 입력한 이름·이메일 변수에 맞춰 모드를 제안하며, 입력값이 없으면 `0`입니다.
비대화형 설치와 `--dry`는 질문 없이 기본값을 사용합니다. `none`은 이전 선택을 갱신하지 않습니다.

```bash
# Git만 대화형으로 설정
./install_macos.sh --git-only

# 옵션으로 지정하면 메뉴 생략
./install_macos.sh --git-only --git-mode both --dry
./install_macos.sh --git-only --git-mode both
./install_linux.sh --git-only --git-mode work
./install_linux.sh --git-mode none

# 두 경로를 회사용으로 지정
./install_macos.sh --git-only --git-mode both --git-work-dirs '~/projects/work,~/projects/archive'

# 기존 회사 경로를 명시적으로 교체할 때 미리보기
./install_linux.sh --git-only --git-mode both --git-work-dirs '~/git/work/' --replace-git-rules --dry
```

모드는 `--git-mode`, 환경변수 `GIT_MODE`, `install.conf`의 `GIT_MODE`, 메뉴 순서로 결정합니다.
회사 경로는 `--git-work-dirs`, 환경변수 `GIT_WORK_DIRS`, `install.conf`의 `GIT_WORK_DIRS` 순으로 확인합니다.
세 가지가 모두 없으면 저장된 경로 또는 기본값을 제안합니다. 비대화형으로 기존 규칙을 교체할 때는
`--replace-git-rules`가 필요합니다.
선택한 신원의 이름·이메일은 환경변수, 설정 파일, 기존 역할별 파일, 이전 계정별 파일 순으로 찾습니다.
비대화형에서 선택한 신원 정보가 부족하면 패키지 설치와 파일 변경 전에 중단합니다.

```bash
# install.conf 예시 (Git 추적 제외)
GIT_MODE=both
GIT_WORK_DIRS='~/projects/work,~/projects/archive'
GIT_PERSONAL_NAME="Your Name"
GIT_PERSONAL_EMAIL=you@example.com
GIT_ORG_NAME="Your Name"
GIT_ORG_EMAIL=you@company.example
```

`--config ~/my.conf` 또는 `DOTFILES_CONF=~/my.conf`로 설정 파일을 지정할 수 있습니다.
셸 코드로 읽으므로 신뢰하는 파일만 사용하세요. `GIT_PERSONAL_ACCOUNT`와 `GIT_ORG_ACCOUNT`는
이전 계정별 신원 파일을 찾을 때만 사용합니다.

실제 커밋 신원은 저장소 안에서 확인합니다.

```bash
git config --show-origin --get user.email
git var GIT_AUTHOR_IDENT
git var GIT_COMMITTER_IDENT
```

### zsh 파일이 나뉜 이유

| 파일 | 실행 시점 | 넣을 것 |
|---|---|---|
| `.zshenv` | 모든 zsh (스크립트, `zsh -c` 포함) | 환경변수 |
| `.zshrc` | 대화형 셸만 | 플러그인, alias, 프롬프트 |

PATH를 `.zshrc`에 두면 스크립트에서 Homebrew나 `~/.local/bin` 도구를 못 찾습니다.
우선순위는 `~/go/bin`, `~/.local/bin`, Homebrew, 시스템 경로 순입니다.
Zsh의 `path` 배열은 export된 `PATH`와 연결되어 있어 별도의 `export PATH`는 필요하지 않습니다.
VS Code가 시작 파일 실행 후 PATH를 주입하는 경우에는 첫 프롬프트에서 이 순서를 한 번 더 적용합니다.

### `$ZSH_CUSTOM`

oh-my-zsh는 `$ZSH_CUSTOM/*.zsh`를 알파벳 순으로 자동 소싱합니다(플러그인 로드 후, 테마 로드 전).
기본값 `~/.oh-my-zsh/custom` 대신 `~/.config/zsh`를 쓰므로,
**플러그인도 이 아래**에 있어야 합니다. 없으면 조용히 로드되지 않습니다.

파일명 앞의 번호는 소싱 순서용입니다.

### Homebrew 자동완성

`.zshenv`가 Linux와 macOS의 기본 Homebrew 설치 경로를 감지합니다.
시스템 Zsh에서도 자동완성을 사용할 수 있도록 `.zshrc`가 `oh-my-zsh.sh`를 읽기 전에
`$HOMEBREW_PREFIX/share/zsh/site-functions`를 `fpath`에 추가합니다.
빠뜨리면 `gh`, `argocd`, `eksctl`, `istioctl`, `k9s` 등의 completion이 조용히 안 먹습니다.

## 관리

**설정은 리포에서 고치고 설치 스크립트로 반영합니다.** 복사 방식이라 방향이 한쪽입니다 —
`~/.zshrc`를 직접 고쳐도 리포에 올라오지 않고, 다음 설치 때 백업으로 밀려납니다.
아래 명령은 macOS 기준이며 Linux에서는 `./install_linux.sh`를 사용합니다.

```bash
# Edit a config.
vi zsh/zshrc
./install_macos.sh --dry     # Preview changes.
./install_macos.sh

# Find files that differ from the repository.
./install_macos.sh --dry

# Copy a home-side change back to the repository.
cp ~/.zshrc zsh/zshrc && git diff

# Copy VS Code settings changed through the UI.
cp "$HOME/Library/Application Support/Code/User/settings.json" vscode/settings.json && git diff

# Review installed packages and edit the corresponding Brewfile.
brew bundle dump --file=-

# Update one group.
brew bundle install --file=brewfiles/Brewfile.docs

# Update plugins.
./install_macos.sh
```

## 설치 테스트

`./tests/git-identity.sh`는 임시 저장소에서 신원 선택과 커밋 차단을 검증합니다.
`./tests/installer.sh`는 로컬 저장소를 사용해 백업, 재설치, 복제 실패 시 원본 보존을 검증합니다.
두 테스트 모두 임시 홈에서 실행하며 기존 경로 보호와 사용자 지정 XDG 경로도 검사합니다.
macOS에서는 `./tests/rex.sh`로 새 테마 적용, 기존 테마 보존, 반복 실행을 메모리에서 검증합니다.
어느 테스트도 패키지를 설치하거나 실제 Rex 설정을 변경하지 않습니다.

## 주의

- `brew bundle dump --force --file=Brewfile`은 모든 항목을 공통 목록에 덮어씁니다.
  변경 사항은 각 용도별 파일에 반영하세요. 개별 목록으로 `brew bundle cleanup`을 실행하면
  다른 묶음에 속한 패키지까지 제거 대상으로 잡힐 수 있습니다.

- `.gitignore`에 토큰류 패턴이 있지만, 커밋 전 `git diff --cached` 확인 습관을 들이세요.
- `~/.aws`, `~/.kube`, `~/.ssh`, `~/.config/gh`는 의도적으로 추적하지 않습니다.
