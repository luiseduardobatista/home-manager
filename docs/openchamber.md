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
sudo install -d -m 0711 /etc/openchamber
sudo sh -c 'umask 077; set -C; openssl rand -hex 24 > /etc/openchamber/ui-password'
sudo sh -c 'umask 077; set -C; openssl rand -hex 32 > /etc/openchamber/plugin-key'
sudo systemctl start openchamber.service
systemctl status openchamber.service
curl -I http://127.0.0.1:3000
```

Não gere novamente a chave de plugins: ela cifra segredos de extensões existentes.
O diretório `/etc/openchamber` permite travessia (0711) para que o OpenChamber
consiga verificar `policy.json`, sem permitir listar seu conteúdo. Os dois
arquivos de credenciais são privados de root (0600); o systemd usa
`LoadCredential` para entregar ambos somente ao serviço.
A senha da UI pode ser consultada com `sudo cat /etc/openchamber/ui-password`.

O serviço roda como o usuário existente `luisb`, com acesso à sua HOME real,
ao Git e ao SSH. O estado próprio do servidor e do OpenCode permanece em
`/var/lib/openchamber` (configurações, sessões, autenticações do OpenCode e
obras). O serviço não sobrescreve o perfil desktop nem exige copiar os bancos
de dados para a HOME. A configuração editável do OpenCode do servidor também
permanece nesse diretório, separada da configuração declarativa do Home Manager.

### Separação do perfil desktop

O serviço usa os diretórios XDG próprios de configuração, dados, estado e
cache em `/var/lib/openchamber`. Seus plugins, agentes, skills, integrações,
credenciais nativas do OpenCode e sessões permanecem nesse perfil. O
OpenCode não usa o `~/.config/opencode` do desktop como configuração global.
O systemd também oculta, somente dentro do serviço, os diretórios desktop
`~/.config/openchamber` e `~/.config/opencode` (inclusive para evitar a
importação automática de dados legados), além das fontes globais de
compatibilidade da HOME real (`.opencode`, `.agents/skills`, `.claude/skills`
e os arquivos de instruções/configuração no topo da HOME). Caminhos que não
existem na inicialização são ignorados; reinicie o serviço se forem criados
depois. As configurações dos próprios projetos continuam
sendo descobertas normalmente, inclusive `.claude` e `.agents`.

Mantenha as obras em `workspaces` (ou em diretórios de projeto próprios).
O Git continua usando explicitamente `~/.config/git/config`, gerado pelo
Home Manager, inclusive os includes condicionais. O SSH usa o agente do
1Password da HOME real. Não habilite sincronização de conta entre os dois
perfis se quiser manter as integrações e autenticações independentes.
Isso separa os perfis, não constitui uma sandbox: `luisb` ainda pode acessar
a HOME e outros arquivos permitidos ao usuário. Não compartilhe a mesma pasta
de projeto entre as instâncias se não quiser compartilhar seus arquivos e
configurações locais. Ferramentas externas que usam a HOME diretamente
(como CLIs de outros provedores) podem ter autenticação compartilhada;
a separação cobre os dados nativos do OpenCode e OpenChamber.

Como os agentes podem executar comandos com as permissões de `luisb`, eles
podem acessar arquivos pessoais e profissionais. Não exponha a interface
diretamente à internet e não desabilite a autenticação.

### Atualização da instalação anterior

Finalize tarefas em execução, atualize o checkout e, depois de um build
bem-sucedido, pare o serviço antigo antes de aplicar a configuração:

```sh
cd ~/nix
git pull --ff-only
sudo nixos-rebuild build --flake .#laptop
sudo systemctl stop openchamber.service
sudo nixos-rebuild switch --flake .#laptop
sudo systemctl start openchamber.service
systemctl status openchamber.service
```

O systemd usa `StateDirectory=openchamber` para assumir a propriedade do
diretório existente e seu conteúdo em nome de `luisb`, sem mover ou apagar
os arquivos. Não regenere as credenciais da UI ou a chave de plugins.
Os caminhos absolutos das obras existentes continuam válidos.

Confira as sessões, arquivos, configurações e contas conectadas antes de
retomar o trabalho. Credenciais de ferramentas externas específicas da HOME
antiga (por exemplo, Claude Code) continuam no diretório anterior, mas podem
exigir nova autenticação no contexto da HOME real. Não copie arquivos de
credenciais sobre os da sua HOME nem exclua o estado antigo.
Para voltar à configuração anterior, pare o serviço e reponha a propriedade
de `/var/lib/openchamber` ao usuário antigo antes de iniciar aquela geração.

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

### Agente SSH do 1Password

O serviço usa `SSH_AUTH_SOCK` apontando para
`~/.1password/agent.sock` da HOME de `luisb`. O Git usa a configuração pessoal
do Home Manager, e o SSH usa a configuração pessoal de `luisb`. Para testar,
com sua sessão gráfica e o 1Password
em execução, rode:

```sh
SSH_AUTH_SOCK="$HOME/.1password/agent.sock" ssh-add -l
```

Teste um clone/fetch dentro do OpenChamber com o transporte SSH do sistema.
O 1Password pode solicitar aprovação gráfica; o serviço sobe sem sessão
gráfica, mas o uso de chaves depende da disponibilidade do agente.
Não é necessário alterar permissões da HOME nem do socket.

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
cp -a ./tudo-o-que-veio-depois /var/lib/openchamber/workspaces/
```

Também pode adicionar diretamente projetos existentes na sua HOME.
Adicione o caminho absoluto no OpenChamber. Mantenha skills, instruções e
subagentes nos formatos que o OpenCode reconhece. Não é necessário alterar
o formato dos capítulos; importar arquivos não importa automaticamente
conversas antigas do Claude Web. Não rode outra instância usando o mesmo diretório de estado.

## Energia

Somente no laptop, logind ignora o fechamento da tampa e os modos de suspensão
e hibernação são desabilitados. A tela ainda pode desligar normalmente.
O TLP existente foi preservado; nenhum limite de carga específico de hardware
foi presumido. Mantenha boa ventilação e alimentação elétrica. Desligamento
manual, bateria esgotada, queda de internet ou energia interrompem o acesso.

## Manutenção

```sh
sudo systemctl restart openchamber.service
sudo journalctl -u openchamber.service -f
```

Atualize o OpenChamber alterando a revisão do input, atualizando o lock e
reconstruindo o laptop; não use a atualização interna de binários na Nix Store.
Termine tarefas antes de atualizar. As obras permanecem em
`/var/lib/openchamber`; um rollback da geração não reverte seus dados.
Não há backup automático nesta configuração.

Referências: [upstream OpenChamber](https://github.com/openchamber/openchamber),
[Private Relay](https://docs.openchamber.dev/pt-br/private-relay/).
