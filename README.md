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

## Flags de funcionalidades (opcional)

O PEC liga recursos novos por *feature flags* (`bridge.flags.*`). No perfil padrão (`prod`) cada flag precisa da sua propriedade, e as marcadas como piloto só valem em município piloto; o `bridge.flags.experimental` é ignorado em `prod`.

Para estudo local, o `docker-compose.dev-flags.yml` é um override que roda o PEC com o perfil `dev` e liga **todas** as flags, inclusive as ainda não lançadas:

```bash
# subir com as flags
docker compose -f docker-compose.yml -f docker-compose.dev-flags.yml up -d --force-recreate pec

# voltar ao normal
docker compose up -d --force-recreate pec
```

O override define `SPRING_PROFILES_ACTIVE=dev`, `SPRING_DATASOURCE_USERNAME=postgres` (o perfil `dev` do jar usa `esus`) e `BRIDGE_FLAGS_EXPERIMENTAL=true`.

Independente do override, o `docker-compose.yml` já define `BRIDGE_FLAGS_PREVENTCLEARDATABASETREINAMENTO=true`, que impede o PEC de apagar após 10 dias os dados digitados numa instalação de treinamento.

Efeitos do perfil `dev`: log de SQL e do `br.ufsc.bridge` em `DEBUG` (os logs crescem bastante), GraphiQL em `/api/graphql`, integrações apontando para URLs de teste/homologação e analytics desligada. Não use em produção. O modo de treinamento (`tb_config_sistema`) é independente do perfil.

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
