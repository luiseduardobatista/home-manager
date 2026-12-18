# OpenChamber no notebook

A integração usa o módulo NixOS oficial do [OpenChamber v2.10.2](https://github.com/openchamber/openchamber/releases/tag/v2.10.2), fixado por commit em `flake.nix`. O upstream mantém seu próprio nixpkgs e a versão do OpenCode correspondente. Não há instalação via Docker ou npm global, nem alteração do perfil desktop ou do Home Manager standalone.

O serviço roda com a conta de sistema `openchamber`, sem acesso ao home de `luisb` ou ao grupo Docker. Isso reduz o acesso dos agentes a arquivos pessoais e profissionais, mas não é um sandbox completo de código não confiável. O acesso à rede e aos subprocessos necessários continua disponível.

## Instalar

Antes de aplicar, finalize o lock do novo input e valide os dois hosts no checkout:

```bash
cd ~/nix
nix flake lock
git diff -- flake.lock
nix eval --raw .#nixosConfigurations.laptop.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.desktop.config.system.build.toplevel.drvPath
nix build .#nixosConfigurations.laptop.config.system.build.toplevel --no-link
```

O fluxo de backup pode ser validado sem credenciais reais com `bash tests/openchamber-backup.sh` (comandos Restic e systemctl simulados).

O lock deve incorporar o novo input sem atualizar os existentes; revise e versione o diff. O ambiente de implementação não tinha Nix nem acesso de download ao upstream, então o lock, a avaliação e o build real precisam ser concluídos antes de integrar à main.

Crie a senha localmente **antes** do rebuild. Não coloque segredos no checkout nem em `environment.variables`. Use senha longa e aleatória, sem espaços ou quebras de linha internas (por exemplo, gerada no gerenciador de senhas).

```bash
sudo install -d -m 0700 /etc/openchamber-secrets
sudoedit /etc/openchamber-secrets/ui-password
sudo chown root:root /etc/openchamber-secrets/ui-password
sudo chmod 0400 /etc/openchamber-secrets/ui-password

sudo nixos-rebuild switch --flake ~/nix#laptop
sudo systemctl status openchamber.service
sudo journalctl -u openchamber.service -n 100
```

A senha é entregue pela opção upstream `uiPasswordFile`, via systemd LoadCredential. Sem o arquivo, a unidade é ignorada; uma senha vazia impede a inicialização. Para trocar a senha, edite o arquivo e reinicie o serviço; dispositivos podem precisar autenticar novamente.

## Acesso

No notebook, abra <http://127.0.0.1:3000>. Não é necessário fazer login no ambiente gráfico para o serviço funcionar. Use Settings → Machines → Who can use this computer → Use this computer from a phone or another computer → Phone (QR code) → Anywhere. Escaneie o código no [aplicativo oficial](https://openchamber.dev/download/). Para outro desktop, use o link de pareamento conforme a [documentação](https://docs.openchamber.dev/connect-devices/).

O Private Relay é ativado apenas no pareamento e permite acesso por 4G/5G sem IP público, portas abertas ou VPN. O servidor escuta somente em localhost; mesmo na LAN, a conexão móvel pode passar pelo relay. Não compartilhe códigos de pareamento. Revogue dispositivos perdidos. O acesso remoto depende do relay, da rede e da energia da sua casa. Para um navegador comum remoto, use um túnel SSH autenticado, não exponha a porta 3000 no roteador.

## Contas e obras

Abra Settings → Providers e conecte OpenAI com sua conta ChatGPT se a opção estiver disponível. Em Settings → Integrations, instale a integração Claude Code e autentique sua conta. O binário Claude Code é fornecido declarativamente pelo nixpkgs-unstable que já existe no repositório; não precisa executar instalador npm nem instalar Codex CLI ou Pi. O usuário do serviço tem credenciais independentes de `luisb`. O login real e a compatibilidade do SDK com esse pacote Nix precisam ser testados. Não copie tokens para o Git nem reutilize credenciais de trabalho.

Os arquivos e o estado mutável ficam em `/var/lib/openchamber`; os projetos em `/var/lib/openchamber/workspaces`. A pasta é criada no início do serviço. Para importar uma obra já exportada (execute com o serviço parado ou antes de iniciar agentes):

```bash
sudo cp -a /caminho/da/obra /var/lib/openchamber/workspaces/
sudo chown -R openchamber:openchamber /var/lib/openchamber/workspaces
```

Abra o diretório correspondente no OpenChamber e configure skills, instruções e Leads. O conteúdo existente não precisa ser convertido; a importação do histórico de conversas do Claude Web como sessões nativas não está implementada aqui.

## Energia

Somente o perfil laptop ignora o fechamento da tampa e desabilita suspensão e hibernação via systemd. O TLP existente permanece habilitado. Isso também impede suspensão manual enquanto essa configuração estiver ativa. Reinicie para aplicar as mudanças de logind caso necessário. Mantenha ventilação adequada e carregador conectado. O limite de carga é dependente do hardware e não foi configurado. Uma queda prolongada de energia ou internet ainda interrompe o acesso.

## Backup criptografado (opt-in)

O timer roda diariamente às 04:00 (horário local do notebook). Enquanto não existir `/etc/openchamber-secrets/backup.env`, nenhuma cópia será enviada. Não inventamos um remote, destino ou senha. O exemplo de procedimento abaixo usa o Google Drive que você já possui, mas o Restic aceita outros backends.

1. Abra um shell temporário com as ferramentas: `nix shell nixpkgs#rclone nixpkgs#restic`. Configure o Rclone usando um arquivo privado com `sudo "$(command -v rclone)" --config /etc/openchamber-secrets/rclone.conf config`. Faça a autenticação no Google e escolha o nome do remote.
2. Crie `/etc/openchamber-secrets/restic-password` com uma senha forte via `sudoedit`, permissão 0400. Guarde uma cópia independente dessa senha e das informações do destino. Sem ela não há restauração.
3. Inicialize o repositório criptografado com Restic, substituindo REMOTE e PASTA pelo seu destino real (não use literalmente os placeholders). Se já existir, não execute `init` novamente:

```bash
sudo env "RCLONE_CONFIG=/etc/openchamber-secrets/rclone.conf" \
  "$(command -v restic)" -r 'rclone:REMOTE:PASTA' \
  --password-file /etc/openchamber-secrets/restic-password \
  -o "rclone.program=$(command -v rclone)" init
```

O comando de inicialização aponta para o binário Rclone do shell Nix. O serviço já inclui ambos no PATH.

4. Crie `/etc/openchamber-secrets/backup.env` com `sudoedit` e preencha os valores reais:

```dotenv
RESTIC_REPOSITORY=rclone:REMOTE:PASTA
RESTIC_PASSWORD_FILE=/etc/openchamber-secrets/restic-password
RCLONE_CONFIG=/etc/openchamber-secrets/rclone.conf
```

```bash
sudo chmod 0600 /etc/openchamber-secrets/backup.env /etc/openchamber-secrets/rclone.conf
sudo chmod 0400 /etc/openchamber-secrets/restic-password
sudo systemctl start openchamber-backup.service
sudo journalctl -u openchamber-backup.service -n 100
sudo systemctl status openchamber.service
systemctl list-timers openchamber-backup.timer
```

O backup verifica acesso ao repositório antes de parar o servidor, copia o estado inteiro (incluindo bancos de sessão, projetos e credenciais do serviço) e solicita a retomada do servidor mesmo em caso de falha após a parada. O Restic cifra e deduplica o conteúdo. A cópia privada contém identidade do relay e tokens; não compartilhe o repositório ou sua senha. A senha da UI e as credenciais locais do backup ficam fora da cópia e precisam ser mantidas separadamente.

**Atenção:** a cópia interrompe sessões e agentes ativos às 04:00. Escolha outro horário no módulo se necessário antes de ativar o backup. Não há limpeza automática de snapshots; monitore espaço e defina retenção após validar restauração. Se a máquina estiver desligada no horário, não haverá execução compensatória no boot. Para suspender temporariamente o agendamento: `sudo systemctl stop openchamber-backup.timer`; para voltar: `sudo systemctl start openchamber-backup.timer`.

### Restauração e atualização

Usando o mesmo remote, configuração e senha, pare o serviço e restaure primeiro em um diretório separado com `restic restore latest --target /caminho/privado/de/restore`. Faça uma inspeção e compare arquivos antes de substituir `/var/lib/openchamber`. Ajuste a propriedade para `openchamber:openchamber`, preserve a permissão 0700 e reinicie. Teste login, sessões, projetos e dispositivos pareados. Não é necessário restaurar segredos da UI a partir da obra.

Para atualizar, escolha um novo commit/release do upstream, atualize somente o input OpenChamber e faça rebuild. Não use o auto-updater em binários da Nix Store. Faça backup antes e verifique as duas instâncias/hosts novamente.
