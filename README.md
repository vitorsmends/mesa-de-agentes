# Mesa de Agentes

Abra **Mesa de Agentes.app** pelo Finder. Escolha **Mendes** ou **Bianca**, selecione Codex ou Antigravity e use **Escolher pasta** para abrir o projeto. O campo **Modelo** oferece sugestões disponíveis e aceita o identificador de um modelo digitado à mão. Deixe o campo vazio para usar o padrão da CLI.

O app usa `codex` e `agy` instalados e já autenticados na conta macOS em que ele roda. Para usar no outro Mac, copie o app e configure essas duas CLIs na conta dela. Os perfis do app organizam os dados locais. Para contas ou cotas diferentes, autentique as CLIs com as respectivas contas em cada Mac ou usuário do sistema.

**Conversas neste Mac** mostra os chats criados no app pelo perfil selecionado. O app guarda o identificador da conversa e o retoma nas mensagens seguintes. Os chats recebem o nome do Mac e do perfil e ficam em `~/Library/Application Support/Mesa de Agentes/chats.json`. Chats iniciados no terminal ou em outros apps não são importados. Os Macs não sincronizam seu histórico entre si.

**Uso e limites** mostra as cotas reportadas pelo Codex App Server e pelo comando `agy usage`. A seção local soma os tokens informados pelas CLIs por perfil e agente. Esses totais cobrem as conversas da Mesa de Agentes neste Mac. Para Antigravity, o aplicativo calcula a diferença entre totais cumulativos da sessão.

O app inicia as duas CLIs com permissão total por solicitação do usuário. A pasta escolhida é a pasta de trabalho inicial. Com essas permissões, os agentes podem editar arquivos e executar comandos em outras pastas acessíveis à conta do macOS.

Para recompilar no macOS com as Command Line Tools instaladas, execute `./build.sh` nesta pasta.

## Editor LaTeX

Abra **Editor LaTeX** e selecione o arquivo principal do projeto. O editor fica ao lado do chat. **Compilar** salva o fonte, roda `latexmk` na pasta do documento e mostra o PDF em um painel redimensionável dentro da mesma janela do chat e do editor. Após uma compilação bem-sucedida, o painel é atualizado e mantém a página aberta quando ela ainda existe. Use **Ocultar** para fechar o painel e **Ver PDF** para abri-lo novamente. A interface oferece o log da compilação e protege o arquivo contra sobrescrita se o agente o editar no disco enquanto ele estiver aberto no editor. Use **Recarregar** para carregar a versão alterada.

A compilação requer `latexmk` e pdfLaTeX. Projetos LaTeX com bibliografia e arquivos incluídos devem ser abertos pelo arquivo principal. A compilação usa `-no-shell-escape`.

## Instalação pelo Finder

Baixe o ZIP da seção Releases, descompacte, abra **Instalar Mesa de Agentes.app** e clique em **Instalar**. A janela mostra cada etapa e permite abrir o registro se houver erro. O instalador instala as CLIs oficiais ausentes, copia o aplicativo para a pasta **Aplicativos** da sua conta, adiciona atalhos na Mesa e no Dock e abre o navegador para os logins ainda necessários. Para o editor, instale [MacTeX](https://tug.org/mactex/) se ainda não tiver uma distribuição TeX.

O pacote tem assinatura ad hoc e não foi notarizado pela Apple. O macOS pode pedir autorização para abrir o instalador baixado. As contas ChatGPT e Google são autenticadas nos respectivos fluxos oficiais, no navegador.

## Acompanhar ações em outro app

Pedidos como “abra o Safari” ou “acesse o Overleaf” acionam o modo compacto quando identificados. A janela flutuante mostra o andamento e os eventos de ferramentas que a CLI informa. Também é possível acionar o modo pelo botão **Compactar**, interromper a execução ou restaurar a área de trabalho com **Expandir**. O modo compacto não instala ferramentas de navegação ou controle de apps. Essas ações dependem das ferramentas disponíveis no agente.
