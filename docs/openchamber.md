# OpenChamber pessoal no laptop

O host `laptop` importa o módulo NixOS oficial do OpenChamber pelo flake fixado
em uma revisão do upstream. O pacote contém o OpenCode compatível.
O desktop e o Home Manager standalone não habilitam o serviço. Nenhum container,
npm global ou instalação manual do OpenCode é necessário para o servidor.

## Instalação

No checkout do repositório, como seu usuário normal:

```sh
cd ~/nix
sudo nixos-rebuild build --flake ~/nix#laptop
sudo nixos-rebuild switch --flake ~/nix#laptop
```

O serviço está habilitado desde o boot, mas só inicia quando os dois arquivos
abaixo existirem. Crie-os **uma única vez** no notebook (não no checkout).
Os comandos geram valores no próprio notebook, como root, sem gravá-los na
Nix Store ou no Git e sem sobrescrever chaves existentes:

```sh
sudo install -d -m 0700 /etc/openchamber
sudo sh -c 'umask 077; set -C; openssl rand -hex 24 > /etc/openchamber/ui-password'
sudo sh -c 'umask 077; set -C; openssl rand -hex 32 > /etc/openchamber/plugin-key'
sudo systemctl start openchamber.service
systemctl status openchamber.service
curl -I http://127.0.0.1:3000
```

Não gere novamente a chave de plugins: ela cifra segredos de extensões existentes.
O systemd usa `LoadCredential` para entregar ambos os arquivos somente ao serviço.
A senha da UI pode ser consultada com `sudo cat /etc/openchamber/ui-password`.

O serviço roda com o usuário dedicado `openchamber` (sem senha de login nem
grupos de administração), cujo HOME é `/var/lib/openchamber`. Isso mantém as
sessões, configurações, autenticações e obras separadas do ambiente pessoal
`luisb`. Não é uma sandbox completa: os agentes podem executar comandos e
acessar arquivos permitidos a esse usuário. Os diretórios /home e /root são
protegidos pelo systemd. Não conceda acesso ao Docker nem
ao sudo a ele. O OpenChamber escreve seus próprios dados e credenciais no HOME,
fora da Nix Store. Não sincronize esse HOME em um repositório público.

## Acesso e provedores

1. Abra `http://127.0.0.1:3000` no navegador do notebook e entre com a senha.
2. Configure suas contas nos provedores disponíveis pela interface.
3. Em Settings → Machines → Who can use this computer, escolha parear o
   telefone por QR code e selecione Anywhere. Escaneie no aplicativo oficial.
   Repita para outros dispositivos. Teste pela rede celular, não só pelo Wi-Fi.
4. Se necessário, revogue um dispositivo pelo mesmo menu.

O servidor escuta somente em loopback. Não há porta adicional aberta no firewall.
O Private Relay usa conexão de saída e pareamento; depende da infraestrutura
do OpenChamber e das versões compatíveis dos clientes. Não é uma URL pública
para qualquer navegador. Para administrar pelo desktop sem pareamento, use
o SSH já configurado no NixOS, se disponível na rede de confiança:

```sh
ssh -N -L 3000:127.0.0.1:3000 luisb@laptop
```

Acesse localhost:3000 no desktop. Substitua o hostname pelo endereço do notebook
se necessário. Não exponha a porta 3000 no roteador.

O pacote Nix inclui o OpenCode, mas a integração com a assinatura Claude pode
exigir instalar/autenticar o Claude Code pela interface. Essa instalação e as
autenticações não foram verificadas em runtime no NixOS; não presuma que as
franquias ou integrações dos provedores permanecerão invariáveis. Faça uma
conversa e uma delegação de teste antes de migrar suas obras.

## Projetos

Importe a estrutura original de cada obra para o diretório
`/var/lib/openchamber/workspaces`. Por exemplo, a partir da pasta que contém
uma obra exportada:

```sh
sudo cp -a ./tudo-o-que-veio-depois /var/lib/openchamber/workspaces/
sudo chown -R openchamber:openchamber /var/lib/openchamber/workspaces/tudo-o-que-veio-depois
```

Adicione o caminho absoluto no OpenChamber. Mantenha skills, instruções e
subagentes nos formatos que o OpenCode reconhece. Não é necessário alterar
o formato dos capítulos; importar arquivos não importa automaticamente
conversas antigas do Claude Web. Não rode outra instância sobre esse HOME.

## Energia

Somente no laptop, logind ignora o fechamento da tampa e os modos de suspensão
e hibernação são desabilitados. A tela ainda pode desligar normalmente.
O TLP existente foi preservado; nenhum limite de carga específico de hardware
foi presumido. Mantenha boa ventilação e alimentação elétrica. Desligamento
manual, bateria esgotada, queda de internet ou energia interrompem o acesso.

## Backups criptografados (Restic + Rclone)

O timer roda diariamente às 04:00 (horário local do sistema). Não faz nada
enquanto os três arquivos de configuração abaixo não existirem. O destino,
a conta do Google e a senha do backup são escolhidos por você, não pelo flake.
Nenhuma autenticação é versionada.

1. Abra um shell Bash root com `sudo -H bash` e execute:

   ```sh
   umask 077
   install -d -m 0700 /etc/openchamber/backup
   rclone --config /etc/openchamber/backup/rclone.conf config
   ```

   Configure o remote Google Drive real e anote seu nome. Confira o acesso
   com `rclone --config /etc/openchamber/backup/rclone.conf listremotes`.
2. Ainda no shell root, grave o endereço Restic real no arquivo
   `/etc/openchamber/backup/repository`. Use o formato
   `rclone:NOME_DO_REMOTE:PASTA_ESCOLHIDA`, substituindo os dois valores.
   Grave a senha escolhida em `/etc/openchamber/backup/password` com um
   editor local. Guarde essa senha em local independente do notebook.
   Proteja os três arquivos com:

   ```sh
   chmod 600 /etc/openchamber/backup/{repository,password,rclone.conf}
   export RCLONE_CONFIG=/etc/openchamber/backup/rclone.conf
   export RESTIC_REPOSITORY_FILE=/etc/openchamber/backup/repository
   export RESTIC_PASSWORD_FILE=/etc/openchamber/backup/password
   restic init
   restic snapshots
   exit
   ```

   Use `restic init` somente para um destino novo. Para um existente,
   verifique os snapshots sem reinicializá-lo.

3. Sem tarefas em execução, faça o primeiro backup:

   ```sh
   sudo systemctl start openchamber-backup.service
   sudo journalctl -u openchamber-backup.service -n 100 --no-pager
   systemctl status openchamber.service
   systemctl list-timers openchamber-backup.timer
   ```

O serviço de backup verifica o repositório antes de interromper o OpenChamber,
para o servidor durante a captura do HOME e reinicia o serviço caso estivesse
ativo, inclusive após erro ou timeout. Isso evita copiar bancos de sessões
enquanto o servidor está escrevendo. Chaves do relay, credenciais de provedores
e chaves da UI/plugins também ficam no backup **criptografado**. Não compartilhe
o repositório nem a senha. O primeiro backup pode demorar; o timer interrompe
trabalhos ainda ativos às 04:00. Ajuste o horário ou desative o timer se isso
não for aceitável. Não inicie outra instância ou edite as obras durante a captura.
Não há exclusão automática de snapshots; monitore o espaço.

### Restauração de teste

Em um shell root, com as mesmas variáveis do passo 2:

```sh
restic snapshots
restic check
testdir=$(mktemp -d)
restic restore latest --target "$testdir"
ls -la "$testdir/var/lib/openchamber/workspaces"
```

Confira os arquivos e sessões extraídos. Não substitua o HOME ativo; para
restaurar de verdade, pare o serviço, preserve o HOME antigo, copie os dados
recuperados, reponha os arquivos de credenciais e ajuste o dono do HOME para
`openchamber:openchamber`. As credenciais do repositório Restic e do Rclone
devem ser recuperáveis à parte: não são incluídas no backup.

## Manutenção

```sh
sudo systemctl restart openchamber.service
sudo journalctl -u openchamber.service -f
sudo systemctl stop openchamber-backup.timer
sudo systemctl start openchamber-backup.timer
```

Atualize o OpenChamber alterando a revisão do input, atualizando o lock e
reconstruindo o laptop; não use a atualização interna de binários na Nix Store.
Faça backup e termine tarefas antes de atualizar. As obras permanecem em
`/var/lib/openchamber`; um rollback da geração não reverte seus dados.

Referências: [upstream OpenChamber](https://github.com/openchamber/openchamber),
[Private Relay](https://docs.openchamber.dev/pt-br/private-relay/),
[Restic](https://restic.readthedocs.io/en/latest/).
