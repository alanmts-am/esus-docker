## e-SUS Docker

Projeto que reúne o conhecimento necessário para rodar o e-SUS PEC em containers Docker no Linux.

## Como rodar

Antes de mais nada, crie um arquivo `.env` com base no `.env.template`. Ele define a versão do e-SUS, a URL de download e o caminho dos volumes.

> Não altere as variáveis `ESUS_DOWNLOAD_URL` e `ESUS_IMAGE` sem ter certeza — isso pode quebrar o build.

### Setup simples (app + banco)

Apenas o e-SUS PEC e o banco de dados Postgres. Ideal para testes rápidos.

```bash
sudo docker compose -f docker-compose.db.yml up -d
```

### Setup completo (app + banco + workers)

Inclui, além do e-SUS e do banco, uma pipeline de auditoria de SQL:

- **watcher** — lê os logs do container do Postgres via Docker socket, intercepta as queries SQL executadas pelo e-SUS (reconstruindo os valores dos parâmetros no lugar dos `$1`, `$2`...) e publica cada query no Redis
- **redis** — fila que desacopla o watcher do consumer
- **consumer** — consome as queries do Redis e as persiste num banco Postgres separado (`watcher`), com a tabela `queries` contendo: PID da conexão, texto da query, timestamp e tabela afetada

```bash
sudo docker compose up -d
```

## Perfil dev e feature flags (opcional)

O PEC liga recursos novos por *feature flags* (`bridge.flags.*`). No perfil padrão (`prod`), cada flag precisa da sua propriedade e as marcadas como piloto só valem em município piloto. Dois overrides opcionais, que se combinam com o `docker-compose.yml`:

| Arquivo | O que faz |
|---|---|
| `docker-compose.dev.yml` | Roda o PEC com o perfil `dev` do Spring em vez de `prod` |
| `docker-compose.experimental.yml` | Liga **todas** as flags (inclusive as ainda não lançadas) com `BRIDGE_FLAGS_EXPERIMENTAL=true` |

O `experimental` é **ignorado em `prod`**: o `docker-compose.experimental.yml` só tem efeito junto com o `docker-compose.dev.yml`. O perfil `dev` sozinho não liga flag nenhuma.

```bash
# só o perfil dev
docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d --force-recreate pec

# perfil dev + todas as flags
docker compose -f docker-compose.yml -f docker-compose.dev.yml -f docker-compose.experimental.yml up -d --force-recreate pec

# voltar ao normal (prod)
docker compose up -d --force-recreate pec
```

O `docker-compose.dev.yml` define `SPRING_PROFILES_ACTIVE=dev`, `SPRING_DATASOURCE_USERNAME=postgres` (o perfil `dev` do jar usa o usuário `esus`) e `BRIDGE_FLAGS_PREVENTCLEARDATABASETREINAMENTO=true`.

Efeitos do perfil `dev`: log de SQL e do `br.ufsc.bridge` em `DEBUG` (os logs crescem bastante), GraphiQL em `/api/graphql`, integrações apontando para URLs de teste/homologação e analytics desligada. Não use em produção.

### Instalação de treinamento

O modo de treinamento (`tb_config_sistema`, `TREINAMENTO`) é independente do perfil do Spring: não envia dados ao Centralizador Nacional e o PEC apaga os dados digitados após 10 dias. O `docker-compose.dev.yml` define `BRIDGE_FLAGS_PREVENTCLEARDATABASETREINAMENTO=true` para impedir essa limpeza. **A flag só tem efeito fora de `prod`**, por isso ela fica junto com o perfil `dev` e não no `docker-compose.yml`.

## Atualizando para uma nova versão

Cada versão usa o seu próprio diretório de volumes (`$ESUS_VOLUME_PATH/<versao>`). Para levar o banco da versão anterior para a nova:

1. Atualize `ESUS_IMAGE` e `ESUS_DOWNLOAD_URL` no `.env`.
2. Pare o stack da versão anterior: `docker compose stop`.
3. Copie o banco: `./migrate-db.sh <versao_anterior>` (ex.: `./migrate-db.sh 5.5.28`).
4. Suba o stack: `docker compose up -d`. O `init.sh` roda o instalador do PEC (`pec.jar -continue`), que aplica a migration do schema.

O diretório da versão anterior não é alterado, mas só serve de rollback se o PEC antigo não tiver rodado de novo sobre ele. Faça backup antes se o banco for importante.

## Portas

| Serviço     | Host  | Container |
|-------------|-------|-----------|
| e-SUS (HTTP)| 8081  | 8080      |
| e-SUS       | 8082  | 80        |
| e-SUS (TLS) | 8083  | 443       |
| Postgres    | 5543  | 5432      |
