# App de calendário APDIO: análise de modelos sem base de dados central

Dec 21, 2026 · @Sam

## Recomendação

Para a APDIO recomenda-se um modelo híbrido sem base de dados central: eventos publicados como ficheiros num repositório Git com revisão obrigatória (modelo M1) e dados do utilizador guardados apenas no telemóvel (modelo M3). É o modelo com menor superfície de ataque e menor risco RGPD, e cumpre na totalidade 16 dos 20 requisitos “Must” do caderno de requisitos (mais 3 parcialmente), com um custo de operação perto de zero.

- **Ganha-se:** não há servidor aplicacional nem base de dados para atacar; a APDIO não guarda dados pessoais dos utilizadores da app; cada alteração a um evento fica registada e assinada no histórico Git; o alojamento é uma CDN de ficheiros estáticos.
- **Perde-se:** contas de utilizador, sincronização de favoritos entre dispositivos gerida pela APDIO, contador “Tenho interesse”, estatísticas por evento e submissão de eventos dentro da app (passa a ser por formulário web que gera uma proposta para revisão).
- **Quando mudar:** se a APDIO precisar de contas, preços de sócio verificados ou estatísticas detalhadas, o modelo centralizado descrito em [Arquitetura e segurança](https://claude.ai/artifact/EJpk5RZjMKZw9zY8jziZJM) pode ser adicionado mais tarde sem reescrever a app, porque os mesmos ficheiros de eventos passam a alimentar a API.

O modelo baseado num calendário Google ou Microsoft (M2) é o mais rápido de montar, mas é o mais frágil em segurança: qualquer editor publica sem revisão. O modelo federado (M4) não se recomenda nesta fase pela complexidade e pela dificuldade de moderação.

## Os modelos em análise

Compara-se o modelo centralizado já proposto (C) com quatro modelos sem base de dados central (M1 a M4). M3 trata só dos dados do utilizador, por isso combina-se sempre com C, M1 ou M2.

| Modelo | Onde vivem os eventos | Onde vivem os dados do utilizador | Como se publica um evento | Tecnologias típicas |
| --- | --- | --- | --- | --- |
| C. Centralizado (referência) | Base de dados PostgreSQL da APDIO | Base de dados da APDIO | Organizador submete na app ou na web; moderador aprova | API REST, PostgreSQL, fornecedor de identidade OIDC |
| M1. Ficheiros estáticos com Git | Ficheiros YAML ou Markdown num repositório Git; um pipeline gera JSON e ICS publicados numa CDN | Não aplicável (combina com M3) | Formulário web ou editor (por exemplo Decap CMS) cria uma proposta (pull request); um moderador revê e aprova | GitHub ou GitLab, GitHub Actions, CDN (Cloudflare Pages, GitHub Pages) |
| M2. Calendário externo como fonte | Calendário público em Google Calendar ou Microsoft 365, gerido por uma conta da APDIO | Não aplicável (combina com M3) | Um editor com acesso cria o evento diretamente no calendário | Feed ICS público ou API do Google Calendar |
| M3. Local-first | Não aplicável | z | Não aplicável | Base de dados local cifrada (SQLite), notificações locais, cópia de segurança do sistema operativo |
| M4. Federado ou descentralizado | Cada entidade (APDIO, universidades, centros de investigação) publica na sua instância; a app agrega | Nas instâncias onde o utilizador cria conta | Cada entidade publica na sua instância; a APDIO segue as que confia | [Mobilizon](https://en.wikipedia.org/wiki/Mobilizon) (ActivityPub, AGPL), Nostr |

**Notas.**

- Em M1, o “servidor” é o próprio Git: o histórico assinado substitui a base de dados e serve de registo de auditoria.
- Em M1 e M2, notificações push de novos eventos são possíveis sem base de dados através de tópicos do Firebase Cloud Messaging enviados pelo pipeline ([FCM HTTP v1](https://firebase.google.com/docs/cloud-messaging/send/v1-api)). A Google passa a tratar os identificadores dos dispositivos, o que tem de constar da política de privacidade.
- O Mobilizon é mantido desde 2024 pela associação Kaihuri, depois de a Framasoft ter deixado o projeto; a última versão estável referida é a 5.1.0, de dezembro de 2024.

## Análise de segurança

M1 é o único modelo completo sem nenhum risco alto e com risco baixo em 5 das 9 ameaças, porque não existe servidor aplicacional exposto nem dados pessoais guardados pela APDIO; C fica em risco médio em 6 das 9. M2 e M4 têm 3 riscos altos cada: M2 porque um único editor publica sem revisão, M4 porque expõe um servidor complexo e recebe conteúdo de terceiros.

**Superfície de ataque.**

- **C. Centralizado:** API pública, fornecedor de identidade, aplicação web de administração, base de dados com dados pessoais, servidor de push. É a maior superfície, mas também a mais controlável.
- **M1. Ficheiros estáticos:** contas do repositório Git, pipeline de publicação e os seus segredos, formulário de submissão. A CDN só serve ficheiros só de leitura.
- **M2. Calendário externo:** as contas Google ou Microsoft com permissão de edição. Não há nada alojado pela APDIO, mas também não há fluxo de aprovação.
- **M3. Local-first:** apenas o próprio telemóvel e a cópia de segurança do utilizador no iCloud ou Google Drive.
- **M4. Federado:** servidor da instância exposto à internet, protocolo ActivityPub, contas de utilizador na instância e conteúdo recebido de outras instâncias.

**Risco residual por ameaça**, já com os controlos habituais de cada modelo aplicados (avaliação qualitativa; pode ser ajustada na tabela).

| Ameaça | C | M1 | M2 | M3 | M4 |
| --- | --- | --- | --- | --- | --- |
| Fuga de dados pessoais (RGPD) | Médio | Baixo | Baixo | Baixo | Médio |
| Tomada de conta de administrador ou organizador | Médio | Médio | Alto | Não aplicável | Alto |
| Publicação de eventos falsos ou com ligações maliciosas | Baixo | Baixo | Alto | Não aplicável | Alto |
| Ataque ao servidor (injeção, negação de serviço) | Médio | Baixo | Baixo | Não aplicável | Alto |
| Comprometimento da cadeia de fornecimento ou do pipeline | Médio | Médio | Baixo | Baixo | Médio |
| Adulteração dos dados em trânsito ou entre servidores | Baixo | Baixo | Baixo | Não aplicável | Médio |
| Dependência de fornecedor e indisponibilidade | Médio | Baixo | Alto | Médio | Médio |
| Abuso de notificações push (spam para todos) | Médio | Médio | Não aplicável | Baixo | Não aplicável |
| Perda dos favoritos e lembretes do utilizador | Baixo | Não aplicável | Não aplicável | Médio | Médio |

**Controlos obrigatórios no modelo recomendado (M1 + M3).**

| Área | Controlo |
| --- | --- |
| Repositório Git | Organização em nome da APDIO; MFA obrigatória (chaves de segurança ou passkeys) para todos os membros; ramo principal protegido; pelo menos uma aprovação de moderador por alteração; commits assinados |
| Submissão | Formulário com CAPTCHA e limite de pedidos; o formulário só cria propostas, nunca publica; validação do esquema YAML no pipeline; texto convertido para Markdown seguro, sem HTML |
| Pipeline | Ações de terceiros fixadas por hash; permissões mínimas do token; segredos do FCM guardados como segredos do ambiente de produção, com aprovação manual; idealmente federação de identidade em vez de chave JSON |
| Publicação | Só HTTPS com HSTS; ficheiros JSON e ICS com hash publicado e, opcionalmente, assinatura que a app verifica; cabeçalhos de segurança na CDN |
| App | Valida o esquema de cada ficheiro antes de o usar; abre ligações externas no navegador do sistema; base de dados local cifrada; sem SDK de publicidade |
| Push | Só enviado pelo pipeline após aprovação; limite diário de envios; texto gerado a partir de modelo fixo, não de texto livre |
| Cópia do utilizador | Usa a cópia de segurança do sistema (iCloud, Google) cifrada; a APDIO nunca recebe esses dados |

## Vantagens e desvantagens

A troca principal é simples: quanto menos dados a APDIO guarda, mais seguro e barato é o sistema, e menos funcionalidades personalizadas oferece.

| Modelo | Vantagens | Desvantagens |
| --- | --- | --- |
| C. Centralizado | Todas as funcionalidades do caderno de requisitos; contas, sincronização, estatísticas, preços de sócio verificados; controlo total do modelo de dados; auditável com OWASP ASVS | Maior superfície de ataque; a APDIO torna-se responsável pelo tratamento de dados pessoais; custo de alojamento e manutenção contínua; precisa de alguém que responda a incidentes |
| M1. Ficheiros estáticos com Git | Quase nada para atacar; histórico completo, assinado e reversível de cada alteração; revisão obrigatória antes de publicar; alojamento gratuito ou quase; feeds ICS para subscrição em calendários pessoais; fácil de migrar para C mais tarde | Sem contas nem estatísticas por utilizador; moderadores precisam de aprender um fluxo baseado em Git (atenuado com um editor web como o Decap CMS); publicação demora alguns minutos (tempo do pipeline); pesquisa feita no telemóvel, adequada a centenas ou poucos milhares de eventos |
| M2. Calendário externo | Montagem em horas; os organizadores já conhecem Google Calendar ou Outlook; nada para alojar | Não há fluxo de aprovação: quem edita publica; campos limitados (sem tipo, tema, público, preços estruturados, salvo convenções no texto); dependência total de um fornecedor e das suas regras; contas partilhadas são um risco conhecido de spam e fuga de dados |
| M3. Local-first (dados do utilizador) | A APDIO não recolhe dados pessoais; funciona sem rede; lembretes por notificações locais, sem servidor; mais simples de justificar perante o RGPD e as lojas de aplicações | Favoritos não passam entre Android e iOS; perdem-se se o utilizador não tiver cópia de segurança; sem contador “Tenho interesse” nem avisos de alteração dirigidos só a quem guardou o evento (só por tópico) |
| M4. Federado | Cada entidade controla os seus eventos; sem ponto único de falha; ecossistema aberto e alinhado com a ciência aberta | Complexidade técnica elevada; moderação difícil de conteúdo vindo de outras instâncias; poucas instituições portuguesas de IO usam estas plataformas; manutenção do Mobilizon depende de uma pequena associação; a APDIO continua a ter de alojar uma instância |

## Cobertura dos requisitos

Dos 20 requisitos “Must” do [caderno de requisitos](https://claude.ai/artifact/GmCfoy9NcRVH6kLd6NoDBP), o modelo recomendado cumpre 16 na totalidade, 3 em parte e falha apenas o início de sessão (FR-21), que deixa de fazer sentido sem contas.

| Modelo | Cumpre | Em parte | Não cumpre |
| --- | --- | --- | --- |
| C. Centralizado | 20 | 0 | 0 |
| M1 + M3 (recomendado) | 16 | 3 | 1 |
| M4. Federado | 11 | 8 | 1 |
| M2 + M3 | 10 | 8 | 2 |

**Detalhe para o modelo recomendado (M1 + M3).**

| ID | Requisito | Cobertura | Como se cumpre |
| --- | --- | --- | --- |
| FR-01 | Destaques e próximos eventos | Sim | Campo “destaque” no ficheiro do evento |
| FR-02 | Lista e vista mensal | Sim | Na app, a partir do JSON descarregado |
| FR-04 | Pesquisa de texto | Sim | Índice de pesquisa local no telemóvel |
| FR-05 | Filtros | Sim | Taxonomias como campos obrigatórios do ficheiro |
| FR-10 | Página do evento | Sim | Todos os campos definidos no esquema YAML |
| FR-11 | Datas importantes | Sim | Lista de prazos dentro de cada evento |
| FR-12 | Adicionar ao calendário | Sim | Calendário do dispositivo e ficheiro ICS |
| FR-13 | Mapa e direções | Sim | Ligação para Apple Maps ou Google Maps |
| FR-14 | Partilha com ligação direta | Sim | Páginas estáticas por evento geradas pelo pipeline |
| FR-16 | Botão de inscrição | Sim | Ligação externa no navegador do sistema |
| FR-20 | Uso sem conta | Sim | É o único modo de uso |
| FR-21 | Início de sessão | Não | Não existem contas |
| FR-22 | Favoritos sincronizados | Parcial | Só entre dispositivos do mesmo sistema, via cópia iCloud ou Google |
| FR-25 | Apagar conta | Sim | Não se aplica sem contas; “Apagar dados” limpa o telemóvel |
| FR-30 | Lembretes push | Sim | Notificações locais agendadas no telemóvel |
| FR-33 | Preferências de notificações | Sim | Guardadas no telemóvel; tópicos FCM por categoria |
| FR-40 | Submissão por organizadores | Parcial | Formulário web que cria proposta; fora da app |
| FR-41 | Moderação | Sim | Revisão obrigatória da proposta no Git |
| FR-50 | Back office | Parcial | Editor web sobre Git (por exemplo Decap CMS); sem gestão de utilizadores |
| FR-52 | Português e inglês | Sim | Campos pt e en no ficheiro; interface bilingue |

Requisitos “Should” e “Could” que se perdem neste modelo: contador “Tenho interesse” (FR-15), avisos dirigidos a quem guardou um evento alterado (FR-42, fica só por tópico), estatísticas por evento (FR-51, só contagens anónimas da CDN) e ligação à quota de sócio (FR-24).

## RGPD, custos e operação

No modelo recomendado a APDIO deixa de ser responsável por dados pessoais dos utilizadores da app; só trata os dados de contacto dos organizadores que submetem eventos.

| Modelo | Dados pessoais tratados pela APDIO | Obrigações RGPD principais | Custo anual de alojamento (estimativa) | Esforço de operação |
| --- | --- | --- | --- | --- |
| C. Centralizado | Contas, emails, favoritos, preferências, identificadores de dispositivos, registos de acesso | Registo de atividades de tratamento, acordos com subcontratantes, avaliação de impacto recomendada, resposta a pedidos de acesso e apagamento, notificação de violações à CNPD em 72 horas | Centenas a poucos milhares de euros | Contínuo: atualizações, monitorização, cópias de segurança, resposta a incidentes |
| M1 + M3 (recomendado) | Contactos dos organizadores nas propostas; identificadores de dispositivos tratados pela Google se houver push por tópico | Política de privacidade simples; acordo com o fornecedor Git e com a Google (FCM); sem bases de dados de utilizadores | Zero a poucas dezenas de euros | Baixo: rever propostas, manter dependências e o pipeline |
| M2 + M3 | Contactos dos editores do calendário | Acordo com Google ou Microsoft; controlo de quem tem acesso de edição | Zero (ou licenças já existentes) | Muito baixo, mas sem revisão |
| M4. Federado | Contas na instância, perfis públicos, dados replicados para outras instâncias | Como em C, e ainda dados copiados para servidores de terceiros que a APDIO não controla, o que dificulta o direito ao apagamento | Centenas de euros, mais manutenção | Elevado: servidor, atualizações de segurança e moderação federada |

Os custos são ordens de grandeza para comparação, não orçamentos; o custo de desenvolvimento da app é semelhante em todos os modelos, mas C exige ainda o desenvolvimento da API e da aplicação de administração.

**Requisitos das lojas de aplicações.** Sem contas, a app não precisa de “Iniciar sessão com a Apple” nem de apagamento de conta, e as etiquetas de privacidade da App Store e o formulário de segurança de dados do Google Play ficam praticamente vazios, o que acelera a aprovação.

## Arquitetura recomendada

Os eventos só entram no sistema por uma proposta revista; tudo o que o público recebe são ficheiros só de leitura numa CDN, e os dados de cada utilizador ficam no seu telemóvel.

*Diagram: O público nunca escreve diretamente: cada evento passa por revisão (modelo híbrido M1 + M3 · publicação com revisão e leitura só por CDN)*

Uma proposta rejeitada nunca chega ao pipeline. Se a APDIO quiser push de novos eventos, o pipeline envia uma mensagem por tópico ao FCM depois de publicar.

**Caminho de evolução.** Se mais tarde forem precisas contas, preços de sócio ou estatísticas, acrescenta-se a API do modelo C que lê os mesmos ficheiros de eventos. A app passa a usar a API para os dados pessoais e continua a ler os feeds da CDN para os eventos, por isso não é preciso reescrevê-la.

## Decisões e próximos passos

- [ ] A direção da APDIO decide entre o modelo recomendado (M1 + M3) e o centralizado (C), com base nas funcionalidades que se perdem.
- [ ] Confirmar se preços de sócio verificados, contas ou estatísticas são necessários no primeiro ano; se sim, escolher C.
- [ ] Criar a organização Git em nome da APDIO, com MFA obrigatória e regras de revisão.
- [ ] Definir o esquema YAML de um evento a partir do modelo de dados do caderno de requisitos.
- [ ] Escolher a forma de submissão (formulário web, editor Decap CMS ou email para moderadores).
- [ ] Decidir se há notificações push de novos eventos (implica a Google como subcontratante) ou só lembretes locais.
- [ ] Atualizar o caderno de requisitos para refletir o modelo escolhido.

**Fontes** (consultadas em 21/12/2026): [Mobilizon na Wikipédia](https://en.wikipedia.org/wiki/Mobilizon), [Firebase Cloud Messaging HTTP v1](https://firebase.google.com/docs/cloud-messaging/send/v1-api), [Play Integrity API](https://developer.android.com/google/play/integrity/overview), [OWASP MASVS](https://github.com/OWASP/owasp-masvs/releases). As avaliações de risco e os custos são estimativas qualitativas deste documento.
