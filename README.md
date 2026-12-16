# Desafio DevOps

O WhoAmI roda em um cluster K3s com um control plane e três workers. O K3d cria os nós no Docker. O Traefik recebe HTTPS e encaminha a requisição para uma das duas réplicas.

## Executar

Use Docker em execução, K3d, kubectl, OpenSSL, curl e Make. A primeira execução precisa baixar imagens. Reserve memória suficiente no Docker para os quatro nós.

```sh
make up
make verify
make availability
```

- `make up` cria o cluster, gera o certificado local e aplica os manifestos.
- `make verify` valida o certificado, confere a resposta do WhoAmI e comprova que um Pod no namespace `default` tem acesso direto ao Service bloqueado.
- `make availability` drena os Pods do WhoAmI de um worker que hospeda uma réplica, confirma a reposição em outro nó e libera o worker ao sair.
- `make down` apaga o cluster `desafio-devops`. O par TLS local fica em `.local/` para reutilização até expirar.

A URL é [https://whoami.localhost:8443](https://whoami.localhost:8443/). Use o certificado público do projeto para validar uma requisição:

```sh
curl --resolve whoami.localhost:8443:127.0.0.1 \
  --cacert .local/whoami.crt https://whoami.localhost:8443/
```

## Decisões

| Critério        | Implementação                                                                                                                                                                                                                                                                                                 |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Automação       | O YAML do K3d descreve a topologia e os manifestos descrevem o serviço. O GitHub Actions executa os mesmos comandos locais em um runner descartável.                                                                                                                                                          |
| Disponibilidade | WhoAmI e Traefik mantêm duas réplicas em workers distintos. O balanceador do K3d encaminha HTTPS ao NodePort local do Traefik e tenta outro nó se a conexão falhar. O Traefik limita o tempo de conexão com o WhoAmI e repete falhas de rede. O PDB mantém pelo menos uma réplica nas evacuações voluntárias. |
| TLS e acesso    | A API e o HTTPS são publicados em loopback. Um certificado autoassinado com SAN para `whoami.localhost` termina TLS no Traefik. O curl confia nesse certificado explicitamente.                                                                                                                               |
| Rede e execução | Flannel e o controller de NetworkPolicy do K3s fornecem a rede e aplicam a política. O WhoAmI aceita tráfego de Pods do Traefik e tem saída bloqueada. Roda sem root e sem token Kubernetes em namespace com Pod Security `restricted`.                                                                       |

Os quatro nós compartilham o mesmo computador. A demonstração de disponibilidade cobre a evacuação de uma réplica e sua reposição em outro nó. Uma falha do host ou do control plane está fora desse cenário.

O projeto usa sempre `.local/kubeconfig`. Para diagnosticar pelo terminal, use `kubectl --kubeconfig .local/kubeconfig get nodes` ou `kubectl --kubeconfig .local/kubeconfig -n whoami get pods -o wide`. O diretório `.local/` contém a chave TLS e as credenciais de administração do cluster e fica fora do versionamento.

`make up` reutiliza um cluster existente com o nome `desafio-devops` e inicia seus nós se estiver parado. Ele reaplica a configuração do Traefik e do proxy HTTPS. Alterações na topologia de `config/k3d/cluster.yaml` exigem recriar o cluster com `make down` e `make up`.
