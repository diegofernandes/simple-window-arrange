# Política de segurança

O Simple Window Arrange pede a permissão de Acessibilidade do macOS, que dá acesso à interface
de outros apps. Por isso falhas de segurança são tratadas com prioridade.

## Como relatar uma falha

Não abra uma issue pública. Use o relato privado do GitHub: na aba **Security** deste
repositório, clique em **Report a vulnerability**.

Inclua, se puder:

- a versão do app e do macOS;
- os passos para reproduzir;
- o impacto que você vê (o que alguém conseguiria fazer).

Depois da correção publicada, o relato é creditado a você, se quiser.

## O que conta como falha

- Qualquer forma de outro programa usar a permissão de Acessibilidade concedida ao app.
- Execução de código ou travamento causados por um `config.json` malicioso.
- Problemas na assinatura, na notarização ou no processo de atualização do app.

## Garantias do projeto

- O app não usa a rede e não coleta dados.
- O app é assinado com hardened runtime e sem entitlements de exceção.
- O app não monitora o teclado.

## Versões com suporte

Só a versão mais recente recebe correções de segurança.
