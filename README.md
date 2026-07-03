# MinIO on OKE Observability Lab

Laboratório de referência para observabilidade de um **MinIO S3-compatible object storage rodando no Oracle Kubernetes Engine (OKE)**, centralizando métricas no **OCI Monitoring** e logs no **Elastic**, com **OCI Streaming** como barramento Kafka-compatible.

Este README documenta o passo a passo para monitorar o MinIO em execução no OKE.

---

## Aviso importante

> **Este projeto é uma demonstração informacional e técnica.** Ele foi construído para validar padrões de integração entre MinIO, OKE, OCI Monitoring, OCI Management Agent, OCI Streaming, OpenTelemetry Collector, Kafka Connect e Elastic.
>
> As configurações deste repositório **não devem ser promovidas diretamente para produção** sem uma avaliação formal de segurança, resiliência, performance, governança, retenção, criptografia, controle de acesso, isolamento de rede, gerenciamento de segredos e conformidade.
>
> Em ambientes críticos, revise obrigatoriamente: TLS ponta a ponta, private endpoints, Vault, rotação de secrets, least privilege, NetworkPolicies, NSGs, quotas, retenção, backup/DR, sizing, cardinalidade de métricas, lifecycle dos dados, trilhas de auditoria, hardening dos containers, controle de imagens e validação de versão dos conectores.

---

## Sumário

- [1. Objetivo](#1-objetivo)
- [2. Arquitetura final](#2-arquitetura-final)
- [3. O que cada pipeline resolve](#3-o-que-cada-pipeline-resolve)
- [4. Estrutura do repositório](#4-estrutura-do-repositório)
- [5. Pré-requisitos](#5-pré-requisitos)
- [6. Provisionamento OCI via Terraform](#7-provisionamento-oci-via-terraform)
- [7. Deploy do Elastic via ECK](#7-deploy-do-elastic-via-eck)
- [8. Criação dos Data Streams no Elastic](#8-criação-dos-data-streams-no-elastic)
- [9. Deploy do MinIO no OKE](#9-deploy-do-minio-no-oke)
- [10. OCI Management Agent no Kubernetes](#10-oci-management-agent-no-kubernetes)
- [11. Prometheus Data Sources do MinIO no OCI Management Agent](#11-prometheus-data-sources-do-minio-no-oci-management-agent)
- [12. OpenTelemetry Collector para server logs](#12-opentelemetry-collector-para-server-logs)
- [13. Kafka Connect para Elastic](#13-kafka-connect-para-elastic)
- [14. Estímulos e validações](#15-estímulos-e-validações)
- [15. Como consultar no Elastic](#15-como-consultar-no-elastic)
- [16. Troubleshooting](#16-troubleshooting)
- [17. Boas práticas para produção](#17-boas-práticas-para-produção)
- [18. Limpeza do laboratório](#18-limpeza-do-laboratório)
- [19. Referências](#21-referências)

---

## 1. Objetivo

O objetivo deste laboratório é demonstrar uma arquitetura onde:

```text
Métricas MinIO:
MinIO Prometheus endpoint
  -> OCI Management Agent rodando no OKE
  -> OCI Monitoring
  -> Podendo ser exportado para qualquer outro destino como Zabbix e afins.

Server logs MinIO:
MinIO stdout/stderr
  -> OpenTelemetry Collector DaemonSet
  -> OCI Streaming via Kafka-compatible API
  -> Kafka Connect Elasticsearch Sink
  -> Elastic Data Stream

Audit logs S3:
MinIO audit_kafka
  -> OCI Streaming via Kafka-compatible API
  -> Kafka Connect Elasticsearch Sink
  -> Elastic Data Stream
```

Algumas decisões tomadas para o laboratório:

- usar **dois OCI Streams**, um para server logs e outro para audit logs;
- usar **um único Kafka Connect worker** com dois connectors;
- usar **OCI Management Agent dentro do Kubernetes** como StatefulSet;
- usar **Data Streams do Elastic** como destino de logs;
- usar **Elasticsearch 8.x** para compatibilidade com o Confluent Elasticsearch Sink Connector self-managed utilizado no lab;
- usar `protocol_version: 1.0.0` no `kafkaexporter` do OTel Collector para compatibilidade com o OCI Streaming Kafka-compatible endpoint;
- manter o `filelog` do OTel com `start_at: end` por padrão, enviando apenas linhas novas.

---

## 2. Arquitetura final

![Arquitetura final](images/architecture.png)

---

## 3. O que cada pipeline resolve

### 3.1 Métricas

Usadas para health, capacity, quorum, erasure set, drives, latência, API e eventos de heal/replication.

Fluxo:

```text
MinIO /minio/metrics/v3/*
  -> OCI Management Agent Prometheus Data Source
  -> OCI Monitoring namespace custom_minio
```

Principais métricas úteis:

```text
minio_cluster_health_nodes_online_count
minio_cluster_health_nodes_offline_count
minio_cluster_health_drives_online_count
minio_cluster_health_drives_offline_count
minio_cluster_health_capacity_raw_total_bytes
minio_cluster_health_capacity_raw_free_bytes
minio_cluster_health_capacity_usable_total_bytes
minio_cluster_health_capacity_usable_free_bytes
minio_cluster_erasure_set_overall_health
minio_cluster_erasure_set_read_health
minio_cluster_erasure_set_write_health
minio_system_drive_free_bytes
minio_system_drive_used_bytes
minio_system_drive_total_bytes
minio_system_drive_health
minio_system_drive_api_latency_micros
minio_api_requests_total
minio_api_requests_5xx_errors_total
minio_heal_objects_errors_total
```

### 3.2 Server logs

Usados para investigar comportamento interno e operacional do MinIO:

```text
startup
bootstrap
subsystems initialized
drive not found
quorum/storage unavailable
pool.bin write failures
replication/heal issues
configuração inválida
erros internos
```

Exemplo real de server log capturado:

```text
INFO: Unable to use the drive http://minio-1.minio-hl.minio-lab.svc.cluster.local:9000/data: drive not found, will be retried
INFO: Waiting for a minimum of 2 drives to come online
INFO: All MinIO sub-systems initialized successfully
```

### 3.3 Audit logs

Usados para rastreabilidade S3:

```text
quem fez PUT/GET/DELETE/LIST
qual bucket
qual objeto
qual access key
qual status code
qual request id
qual origem
```

Audit logs não substituem server logs. Eles respondem perguntas diferentes.

---

## 4. Estrutura do repositório

```text
.
├── README.md
├── images/
│   └── Imagens para documentação no README
│   └── .gitkeep
├── manifests/
│   ├── elastic/
│   │   ├── 00-namespace.yaml
│   │   ├── 01-elasticsearch.yaml
│   │   └── 02-kibana.yaml
│   ├── kafka-connect/
│   │   ├── 00-namespace.yaml
│   │   ├── 01-serviceaccount.yaml
│   │   ├── 02-kafka-connect.yaml
│   │   ├── elastic-minio-audit.json
│   │   └── elastic-minio-server.json
│   ├── mgmt-agent/
│   │   └── chart-oci-onm-download.sh
│   ├── minio/
│   │   ├── 00-namespace.yaml
│   │   ├── 01-statefulset.yaml
│   │   ├── 02-services.yaml
│   │   └── 03-job-audit-minio.yaml
│   └── otel/
│       ├── 00-namespace.yaml
│       ├── 01-serviceaccount.yaml
│       ├── 02-rbac.yaml
│       ├── 03-configmap.yaml
│       └── 04-daemonset.yaml
└── terraform/
    ├── modules/
    ├── locals.tf
    ├── main.tf
    ├── outputs.tf
    ├── provider.tf
    ├── terraform.tfvars.example
    ├── variables.tf
    └── versions.tf
```

### Arquivos sensíveis que não devem ser commitados

Não commitar:

```text
terraform/.terraform/
terraform.tfstate
terraform.tfstate.backup
terraform.tfvars
*.rsp
*.b64
*.pem
manifests/oci-onm/
Auth Tokens
senhas do usuário elastic
secrets com SASL password
```

Este repositório usa `.gitignore` para reduzir o risco, mas a responsabilidade final por sanitizar artefatos antes de publicar é de quem opera o lab.

---

## 5. Pré-requisitos

### Local

```bash
kubectl
helm
oci
curl
jq, opcional
python, caso não queira utilizar o jq
terraform, se for provisionar OCI por código
```

### OCI

Você precisa de permissões para:

```text
OKE
VCN/Subnets/LB
OCI Streaming
Stream Pool
Connect Harness
IAM user/group/policy/auth token
OCI Management Agent
OCI Monitoring metrics
OCIR, se for publicar imagem própria
```

### Kubernetes

O cluster OKE deve conseguir:

```text
resolver DNS *.svc.cluster.local
criar PVCs via OCI Block Volume CSI
criar LoadBalancer interno para MinIO
sair para streaming.<region>.oci.oraclecloud.com:9092
puxar imagens de docker.io, quay.io, container-registry.oracle.com e registry da Elastic
```

Se os workers não tiverem saída para registries públicos, publique as imagens em OCIR e ajuste os manifests.

---

## 6. Provisionamento OCI via Terraform

### 6.1 Configurar autenticação

Nas variáveis do Terraform vamos setar algumas informações referente a parte de autenticação na OCI que o Terraform irá utilizar. Para isso, antes de configurar via oci-cli, vamos precisar ir na console da OCI -> Profile no canto superior direito -> User settings.

![Caminho ao User settings](images/caminho-ao-user-settings.png)

Copie o OCID do usuário e guarde.

![Copiar OCID do usuário](images/copiar-ocid-do-usuario.png)

Clique em Compartments no menu esquerdo -> vá na sua tenancy (root), copie o OCID e guarde.

![Copiar OCID da tenancy (root)](images/copiar-ocid-da-tenancy.png)

Agora em um terminal digite:

```bash
oci setup config
```

Siga as etapas para configuração, no qual você irá colar as informações copiadas anteriormente, lembrando que o laboratório foi feito na região sa-saopaulo-1. No final da configuração será evidenciado o caminho do arquivo de configuração, vá até ele e copie as informações, pois serão utilizadas nas variáveis do Terraform.

![Caminho do arquivo de configuração](images/caminho-do-arquivo-de-configuracao.png)
![Informações do arquivo de configuração](images/informacoes-do-arquivo-de-configuracao.png)

### 6.2 Configurar variáveis do Terraform

Alterar o arquivo `terraform/terraform.tfvars` com os valores reais:

```hcl
# Cross
tenancy_ocid     = "<ALTERAR_TENANCY_OCID>"     # Ex.: ocid1.tenancy.oc1...
user_ocid        = "<ALTERAR_USER_OCID>"        # Ex.: ocid1.user.oc1...
fingerprint      = "<ALTERAR_FINGERPRINT>"      # Ex.: 36:f4:92:51:fa...
private_key_path = "<ALTERAR_PRIVATE_KEY_PATH>" # Ex.: ~/.oci/config
region           = "<ALTERAR_REGION>"           # Ex.: sa-saopaulo-1
compartment_ocid = "ocid1.compartment.oc1..."   # Ex.: ocid1.compartment.oc1...
project_name     = "minio-obs"
freeform_tags = {
  project     = "minio-obs"
  environment = "demo"
}

# Networking
vcn_cidr                  = "10.1.0.0/16"
control_plane_subnet_cidr = "10.1.0.0/24"
worker_subnet_cidr        = "10.1.10.0/24"
lb_subnet_cidr            = "10.1.20.0/24"

#IAM
runtime_credentials_enabled = true # Se habilitado, o próprio Terraform irá criar as credeniciais e poderão ficar expostas no state do Terraform.
service_user_email          = "<ALTERAR_E-MAIL_USUÁRIO_SERVIÇO>"
minio_metrics_namespace     = "custom_minio"

#Streaming
stream_partitions      = 3
stream_retention_hours = 24

# Kubernetes
kubernetes_version             = ""
node_count                     = 2
node_shape                     = "VM.Standard.E3.Flex"
node_ocpus                     = 2
node_memory_in_gbs             = 16
node_image_id                  = ""
node_image_name_filter         = ""
ssh_public_key                 = ""
pods_cidr                      = "10.244.0.0/16"
services_cidr                  = "10.96.0.0/16"
node_pool_os_type              = "OL8"
node_pool_os_arch_override     = ""
k8s_observability_namespace    = "observability"
kafka_connect_service_account  = "kafka-connect-minio-logs"
otel_collector_service_account = "otel-collector-minio-logs"
mgmt_agent_service_account     = "oci-onm"
```

### 6.3 Subir a infraestrutura

```bash
cd infra/terraform
terraform init
terraform fmt -recursive
terraform validate
terraform plan -out=tfplan
terraform apply tfplan
```

Copie a saída dos outputs, pois serão úteis nas próximas etapas. Caso tenha perdido, utilize o seguinte comando:

```bash
terraform output
```

Pontos de atenção:

- `runtime_streaming_auth_token` é sensível e fica no state se `runtime_credentials_enabled=true`.
- `terraform.tfstate`, `terraform.tfvars` e `.terraform/` não devem ser commitados.
- Se o Terraform falhar com `401-NotAuthenticated` apenas em alguns data sources como `oci_core_services`, `oci_containerengine_cluster_option` ou `oci_core_shapes`, valide se arquivo de configuração está correto da cli, se variáveis de ambiente `OCI_*`/`TF_VAR_*` não estão sobrescrevendo credenciais, e se o usuário tem permissão para Core/OKE/Compute.

## 7. Deploy do Elastic via ECK

### 7.1 Instalar ECK Operator

Este lab usa ECK para deixar o Elastic autocontido no OKE.

Instale o ECK Operator antes dos manifests do Elastic:

```bash
kubectl create -f https://download.elastic.co/downloads/eck/3.4.1/crds.yaml
kubectl apply -f https://download.elastic.co/downloads/eck/3.4.1/operator.yaml
kubectl -n elastic-system get pods -w
```

Aguarde o operator ficar `Running`.

### 7.2 Deploy Elasticsearch e Kibana

```bash
kubectl apply -f manifests/elastic/00-namespace.yaml
kubectl apply -f manifests/elastic/01-elasticsearch.yaml
kubectl apply -f manifests/elastic/02-kibana.yaml
```

Valide:

```bash
kubectl -n elastic-lab get pods
kubectl -n elastic-lab get svc
```

Este lab usa:

```text
Elasticsearch: 8.19.17
Kibana: 8.19.17
```

Motivo: durante o lab, Elasticsearch 9.x retornou erro com o Confluent Elasticsearch Sink Connector self-managed instalado via Confluent Hub, porque o connector enviava headers de compatibilidade `compatible-with=7`, enquanto o Elasticsearch 9.x aceitava compatibilidade 8 ou 9.

### 7.3 Acesso ao Kibana

Senha do usuário `elastic`:

```bash
kubectl -n elastic-lab get secret elastic-lab-es-elastic-user \
  -o go-template='{{.data.elastic | base64decode}}'
echo
```

Acesso local ao Kibana:

Port-forward:

```bash
kubectl -n elastic-lab port-forward svc/elastic-lab-kb-http 5601:5601
```

Acesse:

```text
http://localhost:5601
```

![Página principal do Elastic](images/pagina-principal-do-elastic.png)

Para expor Kibana por LoadBalancer interno, altere o recurso `Kibana` com `spec.http.service.spec.type: LoadBalancer` ou crie um Service separado no namespace `elastic-lab`.

---

## 8. Criação dos Data Streams no Elastic

O lab usa Data Streams porque logs no Elastic devem seguir esse padrão operacional.

Data Streams esperados:

```text
logs-minio-server
logs-minio-audit
```

Para isso, vamos criar via Dev Tools do Kibana. Vá até o Menu -> Management -> Dev Tools.

![Caminho ao Dev Tools](images/caminho-ao-dev-tools.png)

Com a console aberta, digite:

```bash
PUT /_data_stream/logs-minio-server
```

Selecione a linha e clique em "Click to send request"

Você deverá receber o retorno

```bash
{
  "acknowledged": true
}
```

![Criar data stream server](images/criar-data-stream-server.png)

Faça o mesmo para o logs-minio-audit.

![Criar data stream audit](images/criar-data-stream-audit.png)

---

## 9. Deploy do MinIO no OKE

### 9.1 Criar namespace

```bash
kubectl apply -f manifests/minio/00-namespace.yaml
```

### 9.2 Criar secret root do MinIO

```bash
kubectl -n minio-lab create secret generic minio-root \
  --from-literal=MINIO_ROOT_USER='minioadmin' \
  --from-literal=MINIO_ROOT_PASSWORD='<ALTERAR_SENHA_ADMIN>'
```

### 9.3 Criar secret do OCI Streaming Audit

```bash
kubectl -n minio-lab create secret generic minio-audit-kafka \
  --from-literal=MINIO_AUDIT_KAFKA_BROKERS='streaming.<ALTERAR_REGIAO>.oci.oraclecloud.com:9092' \
  --from-literal=MINIO_AUDIT_KAFKA_TOPIC='minio-obs-audit' \
  --from-literal=MINIO_AUDIT_KAFKA_SASL_USERNAME='<ALTERAR_TENANCY>/<ALTERAR_USUARIO>/<ALTERAR_OCID_STREAM_POOL>' \
  --from-literal=MINIO_AUDIT_KAFKA_SASL_PASSWORD='<ALTERAR_AUTH_TOKEN>'
```

Importante:

- `MINIO_AUDIT_KAFKA_TOPIC` deve ser o **nome do Stream**, não o OCID.
- O username usa **Stream Pool OCID**, não Stream OCID.
- Caso esteja utilizando esse projeto de demonstração como uma base mínima para o seu ambiente e a sua tenancy tenha um domain customizado, no MINIO_AUDIT_KAFKA_SASL_USERNAME utilize a estrutura **<ALTERAR_TENANCY>/<ALTERAR_DOMAIN>/<ALTERAR_USUARIO>/<ALTERAR_OCID_STREAM_POOL>**
- Se estiver seguindo esse guia fim a fim, o auth token (caso tenha setado para criar as credenciais via Terraform) e username já estão no output do terraform.
- Se alterar o Secret, reinicie o StatefulSet. Variáveis de ambiente não são recarregadas automaticamente.

### 9.4 Aplicar Services

```bash
kubectl apply -f manifests/minio/02-services.yaml
```

Services criados:

```text
minio-hl           Headless Service para DNS estável dos pods
minio-internal-lb  LoadBalancer interno OCI para API/console
minio-metrics      ClusterIP para scrape interno do Management Agent
```

O Management Agent usa para métricas do Cluster:

```text
http://minio-metrics.minio-lab.svc.cluster.local:9000
```

E usa a seguinte para as métricas dos pods em específico:

```text
http://minio-[0...3].minio-hl.minio-lab.svc.cluster.local:9000
```

### 9.5 Aplicar StatefulSet

```bash
kubectl apply -f manifests/minio/01-statefulset.yaml
kubectl -n minio-lab get pods -w
```

Aguarde todos ficarem como running.

O lab usa 4 réplicas:

```yaml
replicas: 4
podManagementPolicy: Parallel
```

Comando do MinIO:

```bash
minio server --console-address ':9001' \
  http://minio-{0...3}.minio-hl.minio-lab.svc.cluster.local/data
```

### 9.6 Por que não usar 2 réplicas?

Com 2 drives totais, o quorum de escrita fica muito apertado. Qualquer atraso de bootstrap em um pod pode bloquear escrita de metadados internos. Para lab distribuído, use 4 réplicas. Para lab simples, use 1 réplica standalone.

### 9.7 Troca de topologia exige reset de PVCs

Não altere livremente entre:

```text
replicas: 1
replicas: 2
replicas: 4
```

Isso muda a topologia do backend MinIO. Para laboratório, sempre que trocar a topologia:

```bash
kubectl -n minio-lab scale statefulset/minio --replicas=0 || true
kubectl -n minio-lab delete statefulset minio --ignore-not-found
kubectl -n minio-lab delete pvc data-minio-0 data-minio-1 data-minio-2 data-minio-3 --ignore-not-found
kubectl apply -f manifests/minio/01-statefulset.yaml
```

### 9.8 Validar saúde do MinIO

Teste health:

```bash
kubectl run curl-minio-health \
  -n minio-lab \
  --rm -i \
  --restart=Never \
  --image=docker.io/curlimages/curl:latest \
  --command -- \
  curl -I http://minio-metrics.minio-lab.svc.cluster.local:9000/minio/health/cluster
```

Esperado:

```text
HTTP/1.1 200 OK
```
---

## 10. OCI Management Agent no Kubernetes

### 10.1 Realizar o download do Helm do Management Agent

Neste lab, o Management Agent roda dentro do Kubernetes, via chart `oci-onm`, como StatefulSet.

ServiceAccount padrão criado pelo chart:

```text
namespace: oci-onm
serviceAccount: oci-onm
```

Esse ServiceAccount é para RBAC Kubernetes. A publicação de métricas no OCI Monitoring é autorizada por Dynamic Group de `managementagent`.

Para realizar o download, vá até manifests/mgmt-agent/

E execute o script chart-oci-onm-download.sh

```bash
./chart-oci-onm-download.sh
```

Será realizado o download do .tgz **oci-onm-<versão>.tgz**. Descompacte o arquivo usando o comando:

```bash
tar -zxvf oci-onm-<versão>.tgz
```

Será criada uma pasta oci-onm/ que terá o arquivo values.yaml. Será nele que iremos fazer algumas alterações a seguir para o nosso chart do Helm.

### 10.2 Adicionar o nome do cluster OKE

Em values.yaml, adicione o nome do cluster OKE.

```yaml
global:
  namespace: oci-onm
  resourceNamePrefix: oci-onm
  kubernetesClusterID:
  kubernetesClusterName: minio-obs-oke #<- Adicione o nome do cluster OKE criado, caso não tenha utilizado o terraform coloque o nome do seu cluster.
```

### 10.3 Desabilitar Log Analytics do chart

Como os logs vão para Elastic, desabilite o subchart `oci-onm-logan` adicionando o enabled:false:

```yaml
oci-onm-logan:
  enabled: false
  oci-onm-common:
    enabled: false

oci-onm-mgmt-agent:
  enabled: true
```

Se não fizer isso, o Helm pode falhar com:

```text
oci-onm-logan:
- missing properties 'ociLANamespace', 'ociLALogGroupID', 'ociLAClusterEntityID'
```

### 10.4 Colocar Management Agent Install Key

Se usar Terraform, ela já foi criada. Você pode consultar por output e criar o arquivo (necessário ser o arquivo em base64, apenas a key em base64 não funciona.):

```bash
terraform output -raw mgmt_agent_key
```

Crie o arquivo `input.rsp`:

```bash
cat > input.rsp <<EOF
ManagementAgentInstallKey = <management-agent-install-key>
AgentDisplayName =
EOF
```

Ou ir na console da OCI -> Menu -> Observability & Management -> Management Agent -> Downloads and Keys -> procurar por minio-obs-key -> Clicar nos três pontinhos -> Download key to file. Após o download, renomeie para input.rsp.

![Caminho para a chave do agente](images/caminho-para-a-chave-do-agente.png)
![Download do arquivo com a chave](images/download-do-arquivo-com-a-chave.png)

Encode em base64:

Linux/macOS:

```bash
base64 -w 0 input.rsp > input.rsp.b64
```

Git Bash:

```bash
base64 input.rsp | tr -d '\r\n' > input.rsp.b64
```

PowerShell:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$PWD\input.rsp")) | Out-File -NoNewline input.rsp.b64
```

Coloque o conteúdo de `input.rsp.b64` em:

```yaml
oci-onm-mgmt-agent:
  mgmtagent:
    installKeyFileContent: "<base64-do-input-rsp>"
```

Não coloque apenas a install key bruta. O chart espera o arquivo `input.rsp` inteiro em base64.

### 10.4 Instalar

Antes da instalação do Helm, faça a validação do chart. Dentro de manifests/mgmt-agent/, rode o comando:

```bash
helm template ./oci-onm/
```

Será retornado algumas informações, valide se tenha algum erro e caso não tenha, prossiga com a instalação rodando o comando:

```bash
helm install mgmtagent-monitoring ./oci-onm/ -n default
```

Valide:

```bash
kubectl -n oci-onm get pods
kubectl -n oci-onm logs -f statefulset/oci-onm-mgmt-agent
```

Se precisar forçar limpeza de configuração antiga no lab, atualize `cleanupEpochTime` no values ou reinstale com novo valor.

---

## 11. Prometheus Data Sources do MinIO no OCI Management Agent

### 11.1 Validação antes de criar DataSource

Execute a partir do namespace do Management Agent:

```bash
kubectl run curl-minio-metrics \
  -n oci-onm \
  --rm -i \
  --restart=Never \
  --image=docker.io/curlimages/curl:latest \
  --command -- \
  curl -sS http://minio-metrics.minio-lab.svc.cluster.local:9000/minio/metrics/v3/cluster/health | head
```

Se esse `curl` não funcionar, o DataSource também não funcionará.

### 11.2 Criar via Console

No OCI Console, vá no Menu -> Observability & Management -> Management Agent -> Agents -> Clique no agente -> Manage DataSources -> Add DataSource

![Caminho para o agente](images/caminho-para-o-agente.png)
![Agente](images/agente.png)
![Adicionar datasource](images/adicionar-datasource.png)

Preencha as seguintes informações:

Campos:

Tela principal
```text
DataSource type: Prometheus
Name: minio-cluster-health
Metric compartment: minio
Metric namespace: custom_minio
URL: http://minio-metrics.minio-lab.svc.cluster.local:9000/minio/metrics/v3/cluster/health
```

Custom metric dimensions:
```text
app = minio
environment = lab
cluster = oke-minio-lab
k8s_namespace = minio-lab
```

Optional properties:
```text
allowMetrics: *
resourceGroup: minio-lab
scheduleMins: 1 minute
```

Clique em Add. Irá aparecer um pop-up de solicitação de criação com sucesso. Esse primeiro foi um exemplo para sabermos como criarmos, a seguir terão informações para Datasources globais (do cluster) e especificos do pod. Realize a criação de cada um deles, assim como foi criado esse primeiro.

minio-cluster-erasure-set
---
Tela principal
```text
DataSource type: Prometheus
Name: minio-cluster-erasure-set
Metric compartment: minio
Metric namespace: custom_minio
URL: http://minio-metrics.minio-lab.svc.cluster.local:9000/minio/metrics/v3/cluster/erasure-set
```

Custom metric dimensions:
```text
app = minio
environment = lab
cluster = oke-minio-lab
k8s_namespace = minio-lab
```

Optional properties:
```text
allowMetrics: *
resourceGroup: minio-lab
scheduleMins: 1 minute
```

minio-cluster-usage-buckets
---
Tela principal
```text
DataSource type: Prometheus
Name: minio-cluster-usage-buckets
Metric compartment: minio
Metric namespace: custom_minio
URL: http://minio-metrics.minio-lab.svc.cluster.local:9000/minio/metrics/v3/cluster/usage/buckets
```

Custom metric dimensions:
```text
app = minio
environment = lab
cluster = oke-minio-lab
k8s_namespace = minio-lab
```

Optional properties:
```text
allowMetrics: *
resourceGroup: minio-lab
scheduleMins: 1 minute
```

minio-heal
---
Tela principal
```text
DataSource type: Prometheus
Name: minio-heal
Metric compartment: minio
Metric namespace: custom_minio
URL: http://minio-metrics.minio-lab.svc.cluster.local:9000/minio/metrics/v3/heal
```

Custom metric dimensions:
```text
app = minio
environment = lab
cluster = oke-minio-lab
k8s_namespace = minio-lab
```

Optional properties:
```text
allowMetrics: *
resourceGroup: minio-lab
scheduleMins: 1 minute
```

minio-replication
---
Tela principal
```text
DataSource type: Prometheus
Name: minio-replication
Metric compartment: minio
Metric namespace: custom_minio
URL: http://minio-metrics.minio-lab.svc.cluster.local:9000/minio/metrics/v3/replication
```

Custom metric dimensions:
```text
app = minio
environment = lab
cluster = oke-minio-lab
k8s_namespace = minio-lab
```

Optional properties:
```text
allowMetrics: *
resourceGroup: minio-lab
scheduleMins: 1 minute
```

Agora vamos para a criação dos Datasources por pod, aqui será evidenciado um único exemplo, refaça o restante alterando para o id do pod em si.

minio-0-api-requests # <- Altere para o ID sequencial de cada pod (seguindo o laboratório até o 3)
---
Tela principal
```text
DataSource type: Prometheus
Name: minio-0-api-requests
Metric compartment: minio
Metric namespace: custom_minio
URL: http://minio-0.minio-hl.minio-lab.svc.cluster.local:9000/minio/metrics/v3/api/requests # <- Altere para o ID sequencial de cada pod (seguindo o laboratório até o 3)
```

Custom metric dimensions:
```text
app = minio
environment = lab
cluster = oke-minio-lab
k8s_namespace = minio-lab
pod = minio-0 # <- Altere para o ID sequencial de cada pod (seguindo o laboratório até o 3)
```

Optional properties:
```text
allowMetrics: *
resourceGroup: minio-lab
scheduleMins: 1 minute
```

minio-0-system-drive # <- Altere para o ID sequencial de cada pod (seguindo o laboratório até o 3)
---
Tela principal
```text
DataSource type: Prometheus
Name: minio-0-system-drive
Metric compartment: minio
Metric namespace: custom_minio
URL: http://minio-0.minio-hl.minio-lab.svc.cluster.local:9000/minio/metrics/v3/system/drive # <- Altere para o ID sequencial de cada pod (seguindo o laboratório até o 3)
```

Custom metric dimensions:
```text
app = minio
environment = lab
cluster = oke-minio-lab
k8s_namespace = minio-lab
pod = minio-0 # <- Altere para o ID sequencial de cada pod (seguindo o laboratório até o 3)
```

Optional properties:
```text
allowMetrics: *
resourceGroup: minio-lab
scheduleMins: 1 minute
```

Durante a validação inicial, pode usar:

```text
allowMetrics: *
```

Depois substitua por allowlist para reduzir cardinalidade e custo.

### 11.5 Allowlist recomendada

Cluster health:

```text
minio_cluster_health_nodes_online_count,minio_cluster_health_nodes_offline_count,minio_cluster_health_drives_online_count,minio_cluster_health_drives_offline_count,minio_cluster_health_capacity_raw_total_bytes,minio_cluster_health_capacity_raw_free_bytes,minio_cluster_health_capacity_usable_total_bytes,minio_cluster_health_capacity_usable_free_bytes
```

Erasure set:

```text
minio_cluster_erasure_set_overall_health,minio_cluster_erasure_set_read_health,minio_cluster_erasure_set_write_health,minio_cluster_erasure_set_online_drives_count
```

Drive:

```text
minio_system_drive_used_bytes,minio_system_drive_free_bytes,minio_system_drive_total_bytes,minio_system_drive_io_errors_total,minio_system_drive_timeout_errors_total,minio_system_drive_availability_errors_total,minio_system_drive_api_latency_micros,minio_system_drive_health
```

API:

```text
minio_api_requests_total,minio_api_requests_errors_total,minio_api_requests_4xx_errors_total,minio_api_requests_5xx_errors_total,minio_api_requests_canceled_total,minio_api_requests_ttfb_seconds_distribution,minio_api_requests_traffic_sent_bytes,minio_api_requests_traffic_received_bytes
```

Heal:

```text
minio_heal_objects_total,minio_heal_objects_heal_total,minio_heal_objects_errors_total,minio_heal_objects_lock_errors_total,minio_heal_time_last_activity_seconds
```

### 11.6 Ver no OCI Monitoring

Para visualizar as métricas, no console da OCI vá em Menu -> Observability & Management -> Monitoring -> Metrics Explorer. Clique em Add Query

![Caminho para o OCI Monitoring](images/caminho-para-o-oci-monitoring.png)
![Adicionar query](images/adicionar-query.png)

Use:

```text
Name: Disco livre
Compartment: minio
Metric namespace: custom_minio
Resource group: minio-lab
Metric name: minio_system_drive_free_bytes
Interval: 1 minute
Statistic: Mean
```

Clique em Add.

![Query adicionada](images/query-adicionada.png)

---

## 12. OpenTelemetry Collector para server logs

### 12.1 Criar namespace/RBAC

```bash
kubectl apply -f manifests/otel/00-namespace.yaml
kubectl apply -f manifests/otel/01-serviceaccount.yaml
kubectl apply -f manifests/otel/02-rbac.yaml
```

### 12.2 Criar secret Kafka para server logs

```bash
kubectl -n observability create secret generic minio-server-kafka \
  --from-literal=OCI_STREAMING_BOOTSTRAP_SERVERS="${KAFKA_BOOTSTRAP_SERVERS}" \
  --from-literal=OCI_STREAMING_SERVER_LOGS_TOPIC='minio-obs-server' \
  --from-literal=OCI_STREAMING_SASL_USERNAME="${KAFKA_SASL_USERNAME}" \
  --from-literal=OCI_STREAMING_AUTH_TOKEN="${KAFKA_AUTH_TOKEN}"
```

```bash
kubectl -n observability create secret generic minio-server-kafka \
  --from-literal=OCI_STREAMING_BOOTSTRAP_SERVERS='streaming.<ALTERAR_REGIAO>.oci.oraclecloud.com:9092' \
  --from-literal=OCI_STREAMING_SERVER_LOGS_TOPIC='minio-obs-server' \
  --from-literal=OCI_STREAMING_SASL_USERNAME='<ALTERAR_TENANCY>/<ALTERAR_USUARIO>/<ALTERAR_OCID_STREAM_POOL>' \
  --from-literal=OCI_STREAMING_AUTH_TOKEN='<ALTERAR_AUTH_TOKEN>'
```

Importante:

- Agora é o OCI Streaming de server, não de Audit. Se atente as informações.
- `MINIO_SERVER_KAFKA_TOPIC` deve ser o **nome do Stream**, não o OCID.
- O username usa **Stream Pool OCID**, não Stream OCID.
- Caso esteja utilizando esse projeto de demonstração como uma base mínima para o seu ambiente e a sua tenancy tenha um domain customizado, no MINIO_AUDIT_KAFKA_SASL_USERNAME utilize a estrutura **<ALTERAR_TENANCY>/<ALTERAR_DOMAIN>/<ALTERAR_USUARIO>/<ALTERAR_OCID_STREAM_POOL>**
- Se estiver seguindo esse guia fim a fim, o auth-token (caso tenha setado para criar as credenciais via Terraform) e username já estão no output do terraform.
- Se alterar o Secret, reinicie o StatefulSet. Variáveis de ambiente não são recarregadas automaticamente.

### 12.3 Aplicar ConfigMap e DaemonSet

```bash
kubectl apply -f manifests/otel/03-configmap.yaml
kubectl apply -f manifests/otel/04-daemonset.yaml
kubectl -n observability get pods -l app.kubernetes.io/name=otel-collector-minio-logs -w
```

### 12.4 Config atual do `filelog`

```yaml
receivers:
  filelog/minio:
    include:
      - /var/log/pods/minio-lab_minio-*_*/minio/*.log
    start_at: end
    include_file_path: true
    include_file_name: false
    operators:
      - type: container
        id: container-parser
```

`start_at: end` significa: o Collector ignora o que já existia no arquivo e coleta apenas linhas novas. Isso é desejável para produção para evitar reprocessamento, mas no laboratório pode parecer que os logs "demoram" para aparecer.

Para ler histórico no lab, altere para:

```yaml
start_at: beginning
```

Depois:

```bash
kubectl apply -f manifests/otel/03-configmap.yaml
kubectl -n observability rollout restart daemonset/otel-collector-minio-logs
```

### 13.5 Config do Kafka exporter

```yaml
exporters:
  kafka/minio_server_logs:
    protocol_version: 1.0.0
    logs:
      topic: ${env:OCI_STREAMING_SERVER_LOGS_TOPIC}
      encoding: otlp_json
```

Durante o lab, valores mais altos de `protocol_version` geraram:

```text
request key 3 version returned has max version 5 below the user defined min of 7
request key 3 version returned has max version 5 below the user defined min of 6
```

Ajuste validado:

```yaml
protocol_version: 1.0.0
```

### 12.6 Formato dos server logs no Elastic

Como o exporter usa:

```yaml
encoding: otlp_json
```

os documentos chegam no Elastic como envelope OTLP, com campos como:

```text
resourceLogs.resource.attributes.key
resourceLogs.resource.attributes.value.stringValue
resourceLogs.scopeLogs.logRecords.body.stringValue
```

O campo mais útil para busca textual é:

```text
resourceLogs.scopeLogs.logRecords.body.stringValue
```

Para uma experiência mais amigável em produção, considere inserir um OTel Gateway depois do OCI Streaming:

```text
OTel DaemonSet -> OCI Streaming -> OTel Gateway Kafka Receiver -> Elasticsearch Exporter -> Elastic
```

Assim o Gateway consegue interpretar OTLP e exportar documentos mais naturalizados para o Elastic.

---

## 13. Kafka Connect para Elastic

### 13.1 Criar namespace e ServiceAccount

```bash
kubectl apply -f manifests/kafka-connect/00-namespace.yaml
kubectl apply -f manifests/kafka-connect/01-serviceaccount.yaml
```

### 13.2 Criar secret Kafka Connect

```bash
kubectl -n observability create secret generic kafka-connect \
  --from-literal=KAFKA_BOOTSTRAP_SERVERS='streaming.<ALTERAR_REGIAO>.oci.oraclecloud.com:9092' \
  --from-literal=KAFKA_SASL_USERNAME='<ALTERAR_TENANCY>/<ALTERAR_USUARIO>/<ALTERAR_OCID_STREAM_POOL>' \
  --from-literal=KAFKA_SASL_PASSWORD="${<ALTERAR_AUTH_TOKEN>}" \
  --from-literal=CONNECT_CONFIG_TOPIC='<ALTERAR_CONNECT_HARNESS_OCID>-config' \
  --from-literal=CONNECT_OFFSET_TOPIC='<ALTERAR_CONNECT_HARNESS_OCID>-offset' \
  --from-literal=CONNECT_STATUS_TOPIC='<ALTERAR_CONNECT_HARNESS_OCID>-status' \
  --from-literal=MINIO_SERVER_LOGS_TOPIC='minio-obs-server' \
  --from-literal=MINIO_AUDIT_LOGS_TOPIC='minio-obs-audit'
```

Importante:

- Caso esteja utilizando esse projeto de demonstração como uma base mínima para o seu ambiente e a sua tenancy tenha um domain customizado, no MINIO_AUDIT_KAFKA_SASL_USERNAME utilize a estrutura **<ALTERAR_TENANCY>/<ALTERAR_DOMAIN>/<ALTERAR_USUARIO>/<ALTERAR_OCID_STREAM_POOL>**
- Se estiver seguindo esse guia fim a fim, o auth-token (caso tenha setado para criar as credenciais via Terraform), username e CONNECT_CONFIG_TOPIC, CONNECT_OFFSET_TOPIC e CONNECT_STATUS_TOPIC já estão no output do terraform.
- Se alterar o Secret, reinicie o StatefulSet. Variáveis de ambiente não são recarregadas automaticamente.

### 13.3 Criar secret Elastic para Kafka Connect

```bash
kubectl -n observability create secret generic kafka-connect-elastic \
  --from-literal=ELASTIC_USERNAME='elastic' \
  --from-literal=ELASTIC_PASSWORD='<ALTERAR_PASSWORD_ELASTIC>' \
  --from-literal=ELASTIC_URL='http://elastic-lab-es-http.elastic-lab.svc.cluster.local:9200'
```

### 13.4 Aplicar Kafka Connect

```bash
kubectl apply -f manifests/kafka-connect/02-kafka-connect.yaml
kubectl -n observability rollout status deployment/kafka-connect
```

Valide:

```bash
kubectl -n observability logs deploy/kafka-connect --tail=200
```

Port-forward:

```bash
kubectl -n observability port-forward svc/kafka-connect 8083:8083
```

Teste sem `jq`:

```bash
curl -sS -o connect-root.json -w "HTTP_CODE=%{http_code}\n" http://localhost:8083/
cat connect-root.json
python -m json.tool connect-root.json
```

Ver plugins:

```bash
curl -sS -o connector-plugins.json -w "HTTP_CODE=%{http_code}\n" \
  http://localhost:8083/connector-plugins
cat connector-plugins.json
python -m json.tool connector-plugins.json
```

Procure:

```text
io.confluent.connect.elasticsearch.ElasticsearchSinkConnector
```

### 13.5 Registrar connectors

Antes de realizar o registro, vá em ambos os arquivos elastic-minio-audit.json e elastic-minio-server.json presentes no manifests/kafka-connect/ e coloque a senha do Elastic.

![Senha Elastic](images/senha-elastic.png)

Agora, siga os próximos passos.

Audit:

```bash
curl -sS -X POST \
  -H "Content-Type: application/json" \
  --data-binary @manifests/kafka-connect/elastic-minio-audit.json \
  http://localhost:8083/connectors \
  -o register-audit-response.json \
  -w "HTTP_CODE=%{http_code}\n"

cat register-audit-response.json
python -m json.tool register-audit-response.json
```

Server:

```bash
curl -sS -X POST \
  -H "Content-Type: application/json" \
  --data-binary @manifests/kafka-connect/elastic-minio-server.json \
  http://localhost:8083/connectors \
  -o register-server-response.json \
  -w "HTTP_CODE=%{http_code}\n"

cat register-server-response.json
python -m json.tool register-server-response.json
```

Se você já estiver dentro de `manifests/kafka-connect`, use:

```bash
--data-binary @./elastic-minio-server.json
```

Não use o caminho completo relativo ao repositório quando já estiver dentro da pasta, ou o `curl` pode retornar:

```text
curl: option --data: error encountered when reading a file
```

### 13.6 Validar status

```bash
curl -sS http://localhost:8083/connectors/elastic-minio-audit/status \
  -o status-audit.json
python -m json.tool status-audit.json

curl -sS http://localhost:8083/connectors/elastic-minio-server/status \
  -o status-server.json
python -m json.tool status-server.json
```

Esperado:

```text
connector.state = RUNNING
tasks[0].state = RUNNING
```

---

## 14. Estímulos e validações

### 14.1 Gerar audit logs S3

O MinIO audit Kafka só envia eventos quando há operações S3 reais. Subir o pod não gera audit log suficiente.

Use o Job:

```bash
kubectl -n minio-lab delete job job-audit-minio --ignore-not-found
kubectl apply -f manifests/minio/03-job-audit-minio.yaml
kubectl -n minio-lab logs job/job-audit-minio
```

Esse Job executa:

```text
CreateBucket
PutObject
ListObjects
StatObject
GetObject
DeleteObject
```

### 14.2 Gerar server logs

Server logs aparecem em eventos operacionais. Exemplos:

```bash
kubectl -n minio-lab delete pod minio-0
```

ou:

```bash
kubectl -n minio-lab rollout restart statefulset/minio
```

### 14.4 Validar Kafka Connect consumindo

Logs do Kafka Connect:

```bash
kubectl -n observability logs deploy/kafka-connect --tail=200 | grep -E "minio-obs|Successfully joined|TASK_PUT|ERROR"
```

Se ele mostra:

```text
Successfully joined group
Adding newly assigned partitions: minio-obs-audit-0, ...
```

então o Kafka Connect está consumindo do OCI Streaming.

---

## 15. Como consultar no Elastic

### 15.1 Kibana Data Views


Crie Data Views no Elastic:

```text
logs-minio-audit
logs-minio-server
```

Acesso local ao Kibana:

Port-forward:

```bash
kubectl -n elastic-lab port-forward svc/elastic-lab-kb-http 5601:5601
```

Acesse:

```text
http://localhost:5601
```

![Página principal do Elastic](images/pagina-principal-do-elastic.png)

Na barra de pesquise, procure por Data view e clique na primeira opção.

![Procurar por data view](images/procurar-por-data-view.png)

Clique em Create data view

![Criar data view](images/criar-data-view.png)

Preencha:

```text
Name: logs-minio-audit
Index pattern: logs-minio-audit
Timestamp field: @timestamp
```

Clique em Save data view to Kibana

Faça o mesmo para o server

```text
Name: logs-minio-server
Index pattern: logs-minio-server
Timestamp field: @timestamp
```

### 15.2 Informações no Elastic

Na tela inicial do Elastic vá no Menu -> Analytics -> Discover

![Caminho para visualizar data view](images/caminho-para-visualizar-data-view.png)

Selecione qual data view gostaria de visualizar e será exibido todos os logs ingeridos até aquele momento. Se atente também ao range que está a consulta.

![Data view server](images/data-view-server.png)
![Data view audit](images/data-view-audit.png)

Com `otlp_json`, a mensagem fica em:

```text
resourceLogs.scopeLogs.logRecords.body.stringValue
```

Query útil no Kibana:

```text
resourceLogs.scopeLogs.logRecords.body.stringValue : "drive not found"
```

Outra:

```text
resourceLogs.scopeLogs.logRecords.body.stringValue : "All MinIO sub-systems initialized successfully"
```

---

## 16. Troubleshooting

### 16.1 OTel Collector só envia logs novos

Sintoma:

```text
Collector sobe, mostra Started watching file, mas nada aparece no Elastic por algum tempo.
```

Causa:

```yaml
start_at: end
```

Com `end`, o OTel ignora conteúdo já existente e só envia linhas novas.

Correção para lab:

```yaml
start_at: beginning
```

Depois:

```bash
kubectl apply -f manifests/otel/03-configmap.yaml
kubectl -n observability rollout restart daemonset/otel-collector-minio-logs
```

### 16.2 OTel Kafka exporter com erro de versão

Sintoma:

```text
request key 3 version returned has max version 5 below the user defined min of 7
request key 3 version returned has max version 5 below the user defined min of 6
```

Correção validada:

```yaml
protocol_version: 1.0.0
```

### 16.3 ImagePullBackOff ou ImageInspectError por short name

Sintoma:

```text
short name mode is enforcing
```

Correção:

Use registry explícito:

```text
docker.io/curlimages/curl:latest
docker.io/library/busybox:1.36
docker.io/otel/opentelemetry-collector-contrib:0.139.0
docker.io/confluentinc/cp-kafka-connect:7.9.0
```

### 16.4 Management Agent DataSource ativo, mas métricas não aparecem

Checklist:

1. Confira se o `curl` funciona do namespace `oci-onm`.
2. Confira namespace correto: neste lab é `custom_minio`.
3. Confira resource group: `minio-lab`.
4. Confira policy do Dynamic Group.
5. Reinicie o agente.

Logs típicos de IAM errado:

```text
HTTP 404 NotAuthorizedOrNotFound
Path: /20180401/metrics
```

Policy necessária:

```text
Allow dynamic-group <dg-management-agent> to use metrics in compartment id <metric_compartment_ocid> where target.metrics.namespace = 'custom_minio'
```

### 16.5 Kafka Connect cai com GroupAuthorizationException

Sintoma:

```text
GroupAuthorizationException: Not authorized to access group: minio-lab-connect
Kafka Connect stopping
```

Causa:

Service user/Auth Token não tem permissão suficiente para o Stream Pool/Connect Harness/consumer group.

Correção lab:

```text
Allow group <service-user-group> to manage stream-family in compartment id <compartment_ocid>
```

### 16.6 Kafka Connect não acha tópico interno offset/config/status

Sintoma:

```text
Could not look up partition metadata for topic '<connect-harness-ocid>-offset'
```

Checklist:

```text
CONNECT_CONFIG_TOPIC correto
CONNECT_OFFSET_TOPIC correto
CONNECT_STATUS_TOPIC correto
Connect Harness no mesmo compartment dos Streams
Service user com permissão stream-family
Secret kafka-connect atualizado
Deployment reiniciado após alterar secret
```

### 16.7 Elasticsearch 9.x incompatível com connector

Sintoma:

```text
Accept version must be either version 9 or 8, but found 7
Accept=application/vnd.elasticsearch+json; compatible-with=7
```

Correção do lab:

```text
Use Elasticsearch/Kibana 8.19.17
```

### 16.8 Erro de Data Stream no Elasticsearch

Sintoma:

```text
only write ops with an op_type of create are allowed in data streams
no such index [logs-minio-audit]
```

Correção:

1. Criar index template com `data_stream`.
2. Criar Data Stream antes de registrar connector.
3. Configurar connector com:

```json
"external.resource.usage": "DATASTREAM"
```

### 16.9 Curl não consegue ler arquivo JSON

Sintoma:

```text
curl: option --data: error encountered when reading a file
```

Causa comum:

Você já está dentro da pasta `manifests/kafka-connect` e usou:

```bash
--data @manifests/kafka-connect/elastic-minio-server.json
```

Use:

```bash
--data-binary @./elastic-minio-server.json
```

### 16.10 MinIO com 1 réplica funciona, mas 2 ou 4 dão erro

Com 1 réplica, MinIO roda standalone. Com 2 ou 4, MinIO roda distribuído.

Erros transientes:

```text
drive not found
Storage resources are insufficient for the write operation .minio.sys/pool.bin
Waiting for a minimum of X drives to come online
```

Recomendações:

```text
Use 1 réplica para lab simples.
Use 4 réplicas para lab distribuído.
Evite 2 réplicas com 1 drive por pod.
Sempre limpe PVCs ao trocar topologia.
Use podManagementPolicy: Parallel.
```

### 16.11 Audit logs não chegam no OCI Streaming

Checklist:

```text
O stream minio-obs-audit existe?
MINIO_AUDIT_KAFKA_TOPIC é o nome do stream?
Username SASL usa Stream Pool OCID?
Auth Token está correto?
Secret foi criado antes dos pods subirem?
StatefulSet foi reiniciado após alterar secret?
Foi gerado estímulo S3 real?
Service user tem stream-push?
```

Ver variáveis carregadas pelo pod:

```bash
kubectl -n minio-lab exec minio-0 -- sh -c '
  env | grep MINIO_AUDIT_KAFKA | sed -E "s/(MINIO_AUDIT_KAFKA_SASL_PASSWORD=).+/\1<redacted>/"
'
```

### 16.12 Logs do server parecem pouco úteis

Server logs só ficam ricos quando há eventos operacionais. Em operação normal, o MinIO é relativamente silencioso.

Gere estímulo operacional:

```bash
kubectl -n minio-lab delete pod minio-0
kubectl -n minio-lab rollout restart statefulset/minio
```

Procure por:

```text
ERROR
Unable
Waiting for
initialized
drive not found
Storage resources
```

### 16.13 Documento server log no Elastic ficou aninhado

Com `encoding: otlp_json`, o documento chega como envelope OpenTelemetry. O campo útil é:

```text
resourceLogs.scopeLogs.logRecords.body.stringValue
```

Melhoria futura:

```text
OTel DaemonSet -> OCI Streaming -> OTel Gateway Kafka Receiver -> Elasticsearch Exporter
```

---

## 17. Boas práticas para produção

Este lab valida a arquitetura, mas produção exige mudanças importantes:

### Segurança

```text
Usar TLS no MinIO, Elastic e tráfego interno. Nesse caso, o Management Agent não suporta HTTP, ou teria que utilizar outro agente ou fazer um proxy entre eles.
Usar Vault para secrets.
Remover MINIO_PROMETHEUS_AUTH_TYPE=public.
Não usar root user em jobs de teste.
Usar service accounts MinIO com policy mínima.
Usar NetworkPolicies e NSGs.
Habilitar encryption at rest.
Rever retenção e acesso a audit logs.
```

### Observabilidade

```text
Criar allowlists de métricas em vez de allowMetrics=*.
Definir SLOs e alertas.
Separar dashboards de storage, API, Kubernetes e OCI Block Volume.
Monitorar ausência de métricas.
Monitorar fila/lag do OCI Streaming e Kafka Connect.
```

### MinIO

```text
Usar 4+ drives para topologia distribuída.
Distribuir pods por nodes/ADs.
Evitar 2 pods com 1 drive por pod para referência de produção.
Planejar PV/PVC e classes de storage.
Definir backup/DR.
Validar upgrades com dados reais.
```

### Elastic

```text
Usar TLS.
Usar usuários/roles dedicados.
Definir ILM/DSL para logs e audit.
Separar retenção server vs audit.
Mapear campos úteis.
Considerar OTel Gateway para normalizar OTLP.
```

### OCI Streaming / Kafka Connect

```text
Separar streams por tipo de dado.
Dimensionar partições.
Monitorar consumer lag.
Usar DLQ para documentos malformados.
Evitar policy ampla depois do lab.
Rotacionar Auth Tokens.
```

---

## 18. Limpeza do laboratório

### Kubernetes

```bash
kubectl delete -f manifests/otel/ --ignore-not-found
kubectl delete -f manifests/kafka-connect/ --ignore-not-found
kubectl delete -f manifests/minio/ --ignore-not-found
kubectl delete -f manifests/elastic/ --ignore-not-found
```

PVCs MinIO:

```bash
kubectl -n minio-lab delete pvc data-minio-0 data-minio-1 data-minio-2 data-minio-3 --ignore-not-found
```

PVCs Elastic:

```bash
kubectl -n elastic-lab get pvc
kubectl -n elastic-lab delete pvc -l elasticsearch.k8s.elastic.co/cluster-name=elastic-lab --ignore-not-found
```

### OCI

Se usou Terraform:

```bash
cd terraform
terraform destroy
```

Se criou recursos manualmente, remova:

```text
Streams
Stream Pool
Connect Harness
Service user/Auth Token
Policies
Dynamic Groups
Management Agent
Load Balancers
Block Volumes remanescentes
```

---

## 19. Referências

- OCI Streaming Kafka-compatible API: https://docs.oracle.com/en-us/iaas/Content/Streaming/Tasks/kafkacompatibility_topic-Configuration.htm
- OCI Management Agent Prometheus Data Source: https://docs.oracle.com/en-us/iaas/management-agents/doc/set-management-agents-collect-prometheus-metrics.html
- MinIO metrics: https://docs.min.io/aistor/operations/monitoring/metrics-and-alerts/
- MinIO Kafka audit logs: https://docs.min.io/aistor/reference/aistor-server/settings/metrics-and-logging/kafka-audit-logs/
- OpenTelemetry Kafka exporter: https://github.com/open-telemetry/opentelemetry-collector-contrib/blob/main/exporter/kafkaexporter/README.md
- ECK install: https://www.elastic.co/docs/deploy-manage/deploy/cloud-on-k8s/install-using-yaml-manifest-quickstart
- Confluent Elasticsearch Sink Connector: https://docs.confluent.io/kafka-connectors/elasticsearch/current/overview.html
- Confluent Elasticsearch Sink config reference: https://docs.confluent.io/kafka-connectors/elasticsearch/current/configuration_options.html
- Referência de disclaimer e documentação de lab: https://github.com/rchafik/kafka
- Referência de estrutura de laboratório OCI observability: https://github.com/KaioAmaralB/oci-simple-export-observability
