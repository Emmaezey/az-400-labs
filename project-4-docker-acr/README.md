# AZ-400 Lab, Project 4: Build a Docker image and push it to Azure Container Registry

> **Scenario (from the exam case):** "Project4 will provide support for a build pipeline that creates a Docker image and pushes the image to the Azure Container Registry. Project4 will use an existing Dockerfile."

You will build the same thing three ways: the infrastructure with **Bicep** *or* **Terraform**, then the pipeline with **Azure Pipelines** *and* **GitHub Actions**. A stretch goal runs the image on **AKS (Kubernetes)**.

Time: about 60 to 90 minutes. Cost: an ACR Basic registry costs roughly US$0.17 a day. AKS costs more, so delete everything at the end (step 8).

---

## What is in this folder

```
project-4-docker-acr/
├── app/                      The "existing" app and Dockerfile the pipeline uses
│   ├── server.js             Tiny Node.js web app (no npm dependencies)
│   ├── package.json
│   ├── Dockerfile            Node 22 Alpine, non-root user, health check
│   └── .dockerignore
├── infra/
│   ├── bicep/                main.bicep + main.bicepparam  (ACR, optional AKS + AcrPull role)
│   └── terraform/            providers.tf, variables.tf, main.tf, outputs.tf
├── pipelines/
│   └── azure-pipelines.yml   Docker@2 buildAndPush, optional deploy to AKS
├── .github/workflows/
│   └── docker-acr.yml        GitHub Actions equivalent with OIDC login
└── k8s/
    └── deployment.yaml       Deployment + LoadBalancer Service (stretch goal)
```

## Prerequisites

- An Azure subscription where you can create resource groups and role assignments (Owner, or Contributor + User Access Administrator).
- An Azure DevOps organization and an empty project named `Project4`.
- A GitHub account (for step 6).
- Locally: [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli), Docker Desktop, Git. Terraform 1.6+ if you use the Terraform path.

```bash
az login
az account set --subscription "<your subscription>"
```

Pick a globally unique registry name and use it everywhere below. It must be 5 to 50 lowercase letters and numbers:

```bash
ACR_NAME=acraz400p4$RANDOM     # note the value it prints with: echo $ACR_NAME
RG=rg-az400-p4
LOCATION=eastus
```

---

## Step 1: Run the app locally (prove the Dockerfile works)

```bash
cd app
docker build -t project4-web:local --build-arg APP_VERSION=local .
docker run --rm -p 8080:8080 project4-web:local
# In another terminal:
curl http://localhost:8080        # {"message":"Hello from Project 4 ...","version":"local",...}
curl http://localhost:8080/healthz # ok
```

This is the "existing Dockerfile". The pipeline never writes one; it only points the Docker task at it.

## Step 2: Create the registry with Bicep (option A)

```bash
az group create -n $RG -l $LOCATION
cd infra/bicep
az deployment group create -g $RG -f main.bicep -p acrName=$ACR_NAME
# Stretch goal, also create AKS and grant it AcrPull:
# az deployment group create -g $RG -f main.bicep -p acrName=$ACR_NAME deployAks=true
```

Read the output `acrLoginServer` (for example `acraz400p412345.azurecr.io`).

## Step 2: Create the registry with Terraform (option B)

```bash
cd infra/terraform
cp terraform.tfvars.example terraform.tfvars   # set acr_name to $ACR_NAME
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
terraform init
terraform plan -out tfplan
terraform apply tfplan
terraform output acr_login_server
```

Terraform creates the resource group for you. Use one option, not both, or they will fight over the same resources.

**What to notice in both templates:** `adminUserEnabled: false` / `admin_enabled = false`. The admin account is a single shared password. Pipelines should authenticate with a service principal, managed identity or workload identity instead. For AKS, the cluster's kubelet identity gets the built-in **AcrPull** role on the registry, which is what `az aks update --attach-acr` does for you.

## Step 3: Push the code to Azure Repos

```bash
cd project-4-docker-acr
git init -b main
git add .
git commit -m "Project 4 lab"
git remote add origin https://dev.azure.com/<org>/Project4/_git/Project4
git push -u origin main
```

## Step 4: Create the Docker Registry service connection

In Azure DevOps: **Project settings > Service connections > New service connection > Docker Registry**.

1. Registry type: **Azure Container Registry**.
2. Authentication: **Workload Identity federation** (recommended) or Service Principal.
3. Pick your subscription and registry.
4. Name it **`acr-connection`** (the pipeline expects this name) and tick *Grant access permission to all pipelines* for the lab.

Azure DevOps creates an identity for you and gives it **AcrPush** on the registry.

## Step 5: Create and run the Azure pipeline

1. **Pipelines > New pipeline > Azure Repos Git > Project4 > Existing Azure Pipelines YAML file**, and choose `/pipelines/azure-pipelines.yml`.
2. Run it. The Build stage should go green.
3. Check the registry:

```bash
az acr repository list -n $ACR_NAME -o table
az acr repository show-tags -n $ACR_NAME --repository project4-web -o table
```

You should see the `latest` tag and one tag equal to the build ID.

**The task that does the work:**

```yaml
- task: Docker@2
  inputs:
    command: buildAndPush
    containerRegistry: $(dockerRegistryServiceConnection)   # acr-connection
    repository: project4-web
    Dockerfile: $(Build.SourcesDirectory)/app/Dockerfile
    buildContext: $(Build.SourcesDirectory)/app
    tags: |
      $(Build.BuildId)
      latest
```

Things to try:
- Edit `app/server.js`, commit, and watch the CI trigger start a new build (the trigger only fires for changes under `app/`).
- Open a pull request to `main`. The PR run only *builds* the image, it does not push.

## Step 6: Do the same in GitHub Actions

1. Create a GitHub repository and push the same folder to it.
2. Create an app registration that GitHub can log in as with OIDC (no client secret):

```bash
APP_ID=$(az ad app create --display-name gh-az400-p4 --query appId -o tsv)
az ad sp create --id $APP_ID
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "gh-main",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:<github-user>/<repo>:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'
ACR_ID=$(az acr show -n $ACR_NAME --query id -o tsv)
az role assignment create --assignee $APP_ID --role AcrPush --scope $ACR_ID
```

3. In the GitHub repo, **Settings > Secrets and variables > Actions**:
   - Secrets: `AZURE_CLIENT_ID` (= `$APP_ID`), `AZURE_TENANT_ID` (`az account show --query tenantId -o tsv`), `AZURE_SUBSCRIPTION_ID`.
   - Variables: `ACR_NAME`.
4. Push a change under `app/`, or run the workflow from the **Actions** tab. A new tag equal to the commit SHA appears in ACR.

Note that the role is **AcrPush** at the registry scope, not Contributor on the subscription. That is least privilege.

## Step 7 (stretch): Run the image on AKS

1. Deploy the infra again with AKS turned on (`deployAks=true` in Bicep or `deploy_aks = true` in Terraform).
2. Create an **Azure Resource Manager** service connection named `azure-rm-connection` and an **Environment** named `dev` (Pipelines > Environments).
3. In `pipelines/azure-pipelines.yml` set `acrLoginServer` to your registry and `deployToAks: true`, then commit.
4. The Deploy stage uses `KubernetesManifest@1`, which swaps the image in `k8s/deployment.yaml` for `<acr>.azurecr.io/project4-web:<BuildId>`.

```bash
az aks get-credentials -g $RG -n aks-az400-p4
kubectl get pods,svc
curl http://<EXTERNAL-IP>/
```

The pods pull from ACR with no image pull secret, because the kubelet identity has AcrPull.

## Step 8: Clean up

```bash
az group delete -n $RG --yes --no-wait        # Bicep path
# or
terraform destroy                             # Terraform path
az ad app delete --id $APP_ID                 # the GitHub OIDC app
```

Also delete the service connections in Azure DevOps.

---

## Exam notes for Project 4

- **What Project 4 needs:** a pipeline using the **Docker task (`Docker@2`)** with `command: buildAndPush`, pointing at the existing Dockerfile, and a **Docker Registry service connection** to ACR. No Dockerfile has to be generated, and no special agent is needed: Microsoft-hosted `ubuntu-latest` agents already have Docker. (Windows container images need a Windows agent.)
- **`buildAndPush` vs separate steps:** `buildAndPush` is `build` + `push` in one step. Use separate `build` and `push` commands when you need extra build arguments, since `buildAndPush` ignores `arguments`.
- **Alternatives you may see in answers:** `az acr build` (ACR Tasks builds the image in Azure, no Docker on the agent), and the classic designer's "Docker" task. In GitHub Actions: `azure/login` + `az acr login` + `docker build/push`, or `docker/login-action` + `docker/build-push-action`.
- **Authentication to ACR, from best to worst:** workload identity federation / managed identity > service principal with AcrPush > admin user. The admin user is off by default and should stay off.
- **ACR roles:** `AcrPull` (pull only, for AKS and App Service), `AcrPush` (pull and push, for CI), `AcrDelete`, `AcrImageSigner`. Owner/Contributor also allow push but are too broad.
- **ACR SKUs:** Basic, Standard, Premium. Only **Premium** gives geo-replication, private endpoints, content trust and higher throughput.
- **AKS and ACR:** attach with `az aks update --attach-acr` (assigns AcrPull to the kubelet identity) instead of image pull secrets.
- **Tagging:** tag with something unique (`$(Build.BuildId)` or the commit SHA) as well as `latest`, so a deployment can point at an exact, immutable image.

### Quick self-check

1. Which task and command push an image from an existing Dockerfile to ACR in Azure Pipelines? *Docker@2, `buildAndPush`.*
2. What must exist in the project before the pipeline can push? *A Docker Registry service connection to the ACR.*
3. Which role should the pipeline identity get on the registry? *AcrPush.*
4. Which role does AKS need, and on what? *AcrPull, on the registry, for the kubelet identity.*
5. Which ACR SKU do you need for geo-replication? *Premium.*
6. How can you build without Docker on the agent? *`az acr build` (ACR Tasks).*
