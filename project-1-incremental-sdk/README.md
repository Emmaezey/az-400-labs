# AZ-400 Hands-on Lab, Project 1: Incremental builds and third-party SDKs

> **Case study requirement:** *"Project1 will provide support for incremental builds and third-party SDK components."*
> Contoso also wants you to **implement build agents for Project 1**, **use Azure resources whenever possible**, **avoid deprecated technologies**, and **automate to minimise admin effort**.

You build everything yourself in this lab. Every part ends with a **✅ Checkpoint** so you know you got it right before moving on. Message me in the thread at any checkpoint (paste the output or a screenshot) and we'll go through it together.

---

## The exam answer in one paragraph

Microsoft-hosted agents give you a **brand-new VM for every job** and you can't pre-install licensed software on them. So they can't do **incremental builds** (no `bin/` and `obj/` from the last run survive) and they don't have your **third-party SDK**. The answer is a **self-hosted agent pool**. To meet *"use Azure resources"* and *"minimise admin effort"*, the modern way to run self-hosted agents on Azure is **Managed DevOps Pools** with **stateful** agents built from a **custom image** that already contains the SDK. Microsoft built it as the successor to Azure Virtual Machine Scale Set agent pools: Azure creates, scales, patches and deletes the agent VMs for you, and you never install the agent by hand.

| Option | Incremental builds | Third-party SDK | Admin effort | Verdict |
|---|---|---|---|---|
| Microsoft-hosted agents | ❌ fresh VM each job | ❌ can't pre-install | None | Wrong for Project 1 |
| Self-hosted agent on a VM you manage | ✅ | ✅ | High (patch, scale, register) | Works, but lots of admin |
| VM Scale Set agent pool | ✅ (if agents aren't recycled) | ✅ custom image | Medium | Older answer |
| **Managed DevOps Pool, stateful, custom image** | ✅ | ✅ | **Low** | **Best answer** |

---

## What you will build

```mermaid
flowchart LR
  subgraph Repo["Your repo (Azure Repos + GitHub)"]
    APP[app/ .NET 10 solution<br/>references Fabrikam SDK]
    PIPE[pipelines/azure-pipelines.yml]
    GHA[.github/workflows/...]
  end
  subgraph Image["Agent image (Packer)"]
    PK[Ubuntu 24.04 + .NET 10<br/>+ Fabrikam Barcode SDK]
  end
  subgraph Azure
    ACG[(Azure Compute Gallery)]
    DC[Dev Center + project]
    MDP[Managed DevOps Pool<br/>Project1-MDP, STATEFUL]
  end
  LOCAL[Local Docker agent<br/>Project1-Docker / GitHub runner]
  PK --> ACG --> MDP
  DC --> MDP
  PIPE -- "pool + ImageOverride demand" --> MDP
  PIPE -- "pool + FABRIKAM_SDK_HOME demand" --> LOCAL
  GHA -- "runs-on: self-hosted, fabrikam-sdk" --> LOCAL
```

### The pieces

| Folder | What it is |
|---|---|
| `vendor-sdk/` | A fictional, "licensed" **Fabrikam Barcode SDK**. Pretend you only have its tarball and can't commit it or get it from nuget.org. |
| `app/` | Contoso Inventory, a .NET 10 solution (Core, CLI, tests). `Core` references the SDK DLL from `$(FABRIKAM_SDK_HOME)`. `Directory.Build.targets` fails with **FAB001** if the SDK isn't on the agent. |
| `scripts/` | `package-vendor-sdk.sh` builds the SDK tarball, `install-vendor-sdk.sh` installs it on an agent, and `show-incremental-stats.sh` reads the MSBuild log and reports **full-build**, **partially-incremental** or **fully-incremental**. |
| `pipelines/` | `azure-pipelines.yml` is the incremental build on self-hosted pools. `hosted-comparison.yml` is the same build on Microsoft-hosted, made to fail on purpose. |
| `.github/workflows/` | The GitHub Actions version on a self-hosted runner. |
| `agent/docker/` | A **free local agent** (Azure Pipelines agent or GitHub runner) with the SDK baked in. |
| `image/packer/` | A Packer template that builds the **agent image** for Managed DevOps Pools. |
| `infra/bicep/`, `infra/terraform/` | The same Azure infrastructure in both tools. Pick one. |

---

## Part 0: Prerequisites

**Accounts (create them in this order)**
1. **An Azure subscription first.** Microsoft now requires an active Azure subscription to *create* a new Azure DevOps organization. If you don't have one, sign up for the Azure free account at https://azure.microsoft.com/en-us/pricing/purchase-options/azure-account (a Microsoft or GitHub account, a phone number for verification and a credit or debit card for identity checks; you get $200 of credit for 30 days and aren't charged unless you move to pay-as-you-go). You need **Owner** on the subscription (the account that signs up gets it), or **Contributor + User Access Administrator**, because the lab assigns an RBAC role.
2. **Then an Azure DevOps organization.** Sign in at https://go.microsoft.com/fwlink/?LinkId=307137 → **New organization** → name, hosting geography and **your Azure subscription for billing**. Afterwards your organization lives at `https://dev.azure.com/<org>`. The free tier still applies: 1 Microsoft-hosted job (30 hours a month), 1 self-hosted job, 5 Basic users.
3. **For Part D only:** Managed DevOps Pools needs the organization **connected to Microsoft Entra ID** (Organization settings → Microsoft Entra) and you as Project Collection Administrator (or agent pool Administrator). An organization created with a personal Microsoft account isn't connected by default. We connect it when we reach Part D.
- A GitHub account (for Part E).

**Tools on your machine**

| Tool | Check |
|---|---|
| Git | `git --version` |
| Docker Desktop / Engine | `docker version` |
| Azure CLI | `az version` (includes Bicep: `az bicep version`) |
| Terraform ≥ 1.9 *(if you choose Terraform)* | `terraform version` |
| Packer ≥ 1.11 | `packer version` |
| .NET 10 SDK *(optional, only to build locally)* | `dotnet --version` |

**Cost:** Parts A to C and E are free within the Azure DevOps free tier. They use the free self-hosted parallel job that every Azure DevOps organization gets. Part D costs a few dollars: a Standard_D2ads_v5 agent VM runs only while jobs run plus the grace period, the Packer build VM runs for about 15 minutes, and the gallery storage is cents. **Do the cleanup step at the end.**

---

## Part A: Put the lab in a repo

1. In Azure DevOps, create a project named **Project1** (Git, Agile).
2. Copy this folder to your machine and push it:
   ```bash
   cd project-1-incremental-sdk
   git init -b main
   git add .
   git commit -m "Project 1 lab"
   git remote add origin https://dev.azure.com/<org>/Project1/_git/Project1
   git push -u origin main
   ```
3. *(For Part E)* Create a **private** GitHub repo named `az400-project1` and push the same code there as a second remote:
   ```bash
   git remote add github https://github.com/<you>/az400-project1.git
   git push -u github main
   ```

✅ **Checkpoint A:** Repos → Files in Azure DevOps shows `app/`, `pipelines/`, `agent/` and the other folders.

---

## Part B: See the problem with Microsoft-hosted agents

1. Pipelines → **New pipeline** → Azure Repos Git → Project1 → **Existing Azure Pipelines YAML file** → `/pipelines/hosted-comparison.yml` → **Run**.
2. Open the job log.

✅ **Checkpoint B:** The step *Show agent state* prints `COLD workspace`, and the build fails with:
```
error FAB001: FABRIKAM_SDK_HOME is not set. The Fabrikam Barcode SDK must be installed on the build agent (use the self-hosted pool).
```
Rename this pipeline **P1-hosted-comparison** (⋯ → Rename/move). You just proved both halves of the requirement.

> 🧠 **Exam tip:** "Install the SDK in a pipeline step every run" is not a real fix. It is slow, it often breaks the SDK licence, and you still don't get incremental builds.

---

## Part C: Your first self-hosted agent (local Docker, free)

This part teaches **agent pools, capabilities, demands and workspace reuse** without spending any Azure money.

### C1. Create the agent pool
Organization settings → Pipelines → **Agent pools** → **Add pool**:
- Pool type: **Self-hosted**
- Name: **Project1-Docker**
- Leave **Grant access permission to all pipelines** unticked. You'll approve the pipeline on its first run, which is good practice.

### C2. Create a PAT for agent registration
User settings → **Personal access tokens** → New token. Scope: **Agent Pools (Read & manage)** only. Expiry: 7 days.

> 🧠 **Exam tip:** That's the *only* scope an agent needs to register. Least privilege is a frequent exam theme.

### C3. Start the agent
```bash
cp agent/docker/.env.example agent/docker/.env      # fill in AZP_URL and AZP_TOKEN
docker compose -f agent/docker/compose.yaml --profile azure up -d --build
docker compose -f agent/docker/compose.yaml logs -f azp-agent
```
Look at `agent/docker/Dockerfile`. The first stage builds the vendor SDK tarball. The second stage installs it into `/opt/fabrikam/barcode-sdk/current` and sets `ENV FABRIKAM_SDK_HOME`. The agent records environment variables as **capabilities** when it registers.

✅ **Checkpoint C3:** The log ends with `Listening for Jobs`. In Agent pools → Project1-Docker → Agents, the agent is **Online**. Open it → **Capabilities**, and `FABRIKAM_SDK_HOME` appears under *System capabilities*.

### C4. Create the main pipeline
Pipelines → New pipeline → `/pipelines/azure-pipelines.yml` → **Save** (don't run yet). Rename it **P1-incremental**.

Read the YAML and find these four things. They're the heart of the lab:
1. `pool.demands: FABRIKAM_SDK_HOME` sends the job only to agents that have that capability.
2. There's **no** `workspace: clean` by default, so the agent keeps the `_work` folder between runs.
3. `checkout: self` with `clean: false` stops git from running `git clean -ffdx`, which would delete `bin/` and `obj/`.
4. The *Report what was recompiled* step parses the detailed MSBuild log.

### C5. Run it three times and watch incremental builds happen

| Run | How | Expected *Show agent* output | Expected *Report* output | Build tag |
|---|---|---|---|---|
| 1 | Run pipeline → Agent pool **Project1-Docker** | `COLD` | Compiled 3, skipped 0 | `full-build` |
| 2 | Run again, change nothing | `WARM` | Compiled 0, skipped 3 | `fully-incremental` |
| 3 | Edit `app/src/Contoso.Inventory.Cli/Program.cs` (for example the title text), commit and push to `main` (CI trigger) | `WARM` | Compiled 1, skipped 2 | `partially-incremental` |

On the first run you'll see **"This pipeline needs permission to access a resource"**. Click **Permit**.

Then run once more with **Force a clean (non-incremental) build** ticked. You're back to `COLD` and `full-build`.

✅ **Checkpoint C:** You have three runs tagged `full-build`, `fully-incremental` and `partially-incremental`, and the **Tests** tab shows 3 passed. Compare the *Build (incremental)* step durations between run 1 and run 2.

> 🧠 **Exam tip:** Know the options. `workspace: clean: outputs | resources | all` sets what gets wiped before a job: `outputs` = the binaries folder `b/`, `resources` = the sources folder `s/`, `all` = the whole pipeline workspace. `checkout: clean: true` runs `git clean -ffdx` + `git reset --hard`. Any of these destroys incremental state.

---

## Part D: The Azure answer, Managed DevOps Pools

Now you replace the Docker container with Azure-managed agents. **Pick Bicep (D2-B) or Terraform (D2-T)**. Both build the same resources in two stages:
- **Stage 1:** Azure Compute Gallery + image definition, Dev Center + Dev Center project.
- **Stage 2:** the Managed DevOps Pool, after Packer has published the image.

### D1. Prepare the subscription (once)
```bash
az login
az account set --subscription "<subscription-id>"
az provider register --namespace Microsoft.DevOpsInfrastructure
az provider register --namespace Microsoft.DevCenter
az provider show -n Microsoft.DevOpsInfrastructure --query registrationState -o tsv   # wait for "Registered"
az provider show -n Microsoft.DevCenter            --query registrationState -o tsv
```
✅ **Checkpoint D1:** Both print `Registered`.

### D2-B. Stage 1 with Bicep
```bash
az group create -n rg-az400p1 -l eastus
# edit infra/bicep/main.bicepparam: set adoOrgUrl. Keep deployPool = false
az deployment group create -g rg-az400p1 \
  --template-file infra/bicep/main.bicep \
  --parameters infra/bicep/main.bicepparam
```
Then let Managed DevOps Pools read your gallery. It uses the **DevOpsInfrastructure** service principal:
```bash
SP_ID=$(az ad sp list --display-name DevOpsInfrastructure --query "[0].id" -o tsv)
GALLERY_ID=$(az sig show -g rg-az400p1 -r galaz400p1 --query id -o tsv)
az role assignment create --assignee-object-id "$SP_ID" --assignee-principal-type ServicePrincipal \
  --role "Compute Gallery Image Reader" --scope "$GALLERY_ID"
```

### D2-T. Stage 1 with Terraform
```bash
cd infra/terraform
cp terraform.tfvars.example terraform.tfvars   # set subscription_id and ado_org_url. Keep deploy_pool = false
terraform init
terraform plan -out stage1.tfplan
terraform apply stage1.tfplan
cd ../..
```
Terraform does the role assignment for you (`azurerm_role_assignment.mdp_gallery_reader`). Notice that the pool uses the **azapi** provider. That's how you manage brand-new Azure resource types from Terraform the day they ship.

✅ **Checkpoint D2:** In the portal, resource group **rg-az400p1** contains `galaz400p1` (with image definition `ubuntu2404-fabrikam-sdk`, which has no versions yet), `dc-az400p1` and `dcp-az400p1`. The gallery's **Access control (IAM)** lists *DevOpsInfrastructure* as *Compute Gallery Image Reader*.

### D3. Build the agent image with Packer
The image is Ubuntu 24.04 + .NET 10 + the Fabrikam SDK. Packer starts a temporary VM, runs `image/packer/provision.sh`, generalizes the VM and publishes **version 1.0.0** to the gallery.

First create the SDK tarball (Packer uploads it into the image):
```bash
# with .NET 10 installed locally:
./scripts/package-vendor-sdk.sh
# or without .NET, use the SDK container:
docker run --rm -v "$PWD:/w" -w /w mcr.microsoft.com/dotnet/sdk:10.0 ./scripts/package-vendor-sdk.sh
ls vendor-sdk/dist/        # fabrikam-barcode-sdk-3.2.0.tar.gz
```
Then build the image (about 15 minutes):
```bash
cd image/packer
cp variables.pkrvars.hcl.example variables.pkrvars.hcl   # set subscription_id and check names
packer init .
packer validate -var-file=variables.pkrvars.hcl .
packer build    -var-file=variables.pkrvars.hcl .
cd ../..
```
✅ **Checkpoint D3:** Packer ends with `ManagedImageSharedImageGalleryId: .../versions/1.0.0`. Gallery → image definition → **Versions** shows `1.0.0` with provisioning state *Succeeded*.

> 🧠 **Why bake the SDK into an image instead of installing it at job start?** It's faster (no per-job install), you can repeat it (versioned image), and it's audited (one place to update the licensed SDK). Admin effort is a new `packer build` when the SDK version changes.

### D4. Stage 2: create the pool
- **Bicep:** set `param deployPool = true` in `main.bicepparam` and run the same `az deployment group create` command again.
- **Terraform:** set `deploy_pool = true` in `terraform.tfvars`, then `terraform plan -out stage2.tfplan` and `terraform apply stage2.tfplan`.

Read the pool definition (`pool` resource) and find:
- `agentProfile.kind: Stateful` with `gracePeriodTimeSpan: 01:00:00`. **This is what enables incremental builds.** After a job, the agent VM stays alive for one hour waiting for the next job, with its `_work` folder intact. *Stateless* would give a fresh VM per job, just like Microsoft-hosted.
- `images[].resourceId` points at your gallery image version, and `aliases: [fabrikam-sdk]`.
- `maximumConcurrency: 1`: one agent, so every run lands on the same machine. That's ideal for the lab.

✅ **Checkpoint D4:** In Azure DevOps, Organization settings → Agent pools now contains **Project1-MDP**. It's created and managed by Azure, so you never registered an agent. In the portal, the pool resource shows *Provisioning state: Succeeded*.

### D5. Run the pipeline on Azure
1. Run **P1-incremental** with Agent pool **Project1-MDP**. Click **Permit** if prompted. The first run waits a few minutes while Azure starts the agent VM.
2. Run it again **within the hour** (inside the grace period).

Look at the YAML: on this pool the demand is `ImageOverride -equals fabrikam-sdk`. Managed DevOps Pools picks the image by **alias**. It doesn't use classic environment-variable capabilities.

✅ **Checkpoint D (the main deliverable):**
- Run 1: `COLD`, tag `full-build`
- Run 2: `WARM`, tag `fully-incremental`, on the **same agent name**
- The *Show agent* step prints `Fabrikam SDK : 3.2.0`

Wait more than an hour and run again: you'll get `COLD`, because the agent was recycled. That's the trade-off between cost and how warm your agents stay. Tune it with `gracePeriodTimeSpan` and *standby agents*.

---

## Part E: The same thing in GitHub Actions

GitHub-hosted runners are ephemeral too, so you need a **self-hosted runner**. Managed DevOps Pools is Azure DevOps-only, so we use the Docker image from Part C in runner mode.

1. GitHub repo → Settings → Actions → Runners → **New self-hosted runner** → Linux. Copy the **token** from the `./config.sh` line. It expires in one hour.
2. Put `GH_REPO_URL` and `GH_RUNNER_TOKEN` in `agent/docker/.env`, then:
   ```bash
   docker compose -f agent/docker/compose.yaml --profile github up -d --build
   ```
3. The runner registers with the labels `self-hosted, Linux, X64, fabrikam-sdk`. The workflow's `runs-on: [self-hosted, linux, fabrikam-sdk]` is GitHub's version of **demands**.
4. Actions → **project1-incremental** → Run workflow. Run it twice.

✅ **Checkpoint E:** The second run's **Summary** shows the *Incremental build* table with Compiled 0 / Mode `fully-incremental`.

> 🧠 **Watch out:** `actions/checkout` defaults to `clean: true`, which deletes `bin/` and `obj/`. The workflow sets it to `false` unless you tick "Force a clean build".
> **Azure-native options for GitHub:** Actions Runner Controller (ARC) on **AKS** with persistent volumes, or GitHub-hosted larger runners with **Azure private networking**.

---

## Part F (stretch): Distribute the SDK through Azure Artifacts

Teams usually share SDK installers through a feed instead of passing files around.
```bash
az extension add --name azure-devops
az artifacts universal publish --organization https://dev.azure.com/<org> --project Project1 \
  --scope project --feed <feed-name> --name fabrikam-barcode-sdk --version 3.2.0 \
  --path vendor-sdk/dist --description "Fabrikam Barcode SDK (licensed, internal only)"
```
Then change `image/packer/provision.sh` to download the SDK with `az artifacts universal download` instead of the uploaded file.

✅ **Checkpoint F:** Artifacts → your feed shows `fabrikam-barcode-sdk 3.2.0` as a **Universal** package.

---

## Part G: Clean up (do this)

```bash
docker compose -f agent/docker/compose.yaml --profile azure --profile github down -v
# Bicep path:
az group delete -n rg-az400p1 --yes --no-wait
# Terraform path:
cd infra/terraform && terraform destroy
```
Then delete the **Project1-Docker** pool, revoke the PAT, and remove the offline runner in GitHub.

---

## Exam cram sheet for Project 1

- **Incremental builds + 3rd-party SDK → self-hosted agents.** Microsoft-hosted = fresh VM per job, so neither works.
- **On Azure with low admin → Managed DevOps Pools** (successor to VMSS agent pools), **stateful** agents, **custom image** from **Azure Compute Gallery**.
- **Stateless vs stateful:** stateless is the more secure default (no leftover state between jobs). Stateful keeps the workspace for incremental builds and caches. Settings: `maxAgentLifetime`, `gracePeriodTimeSpan`.
- **Routing jobs:** classic agents use `demands` on **capabilities** (environment variables and user-defined). Managed DevOps Pools uses `ImageOverride` / `ImageVersionOverride` and others. GitHub uses `runs-on` **labels**.
- **Agent registration PAT scope:** *Agent Pools (Read & manage)*.
- **Workspace options:** `workspace: clean: outputs | resources | all`, and `checkout: clean`.
- **Pool security:** pipelines must be **permitted** to use a pool. Don't tick "grant access to all pipelines" by default.
- **Free tier:** each organization gets **1 self-hosted parallel job** with unlimited minutes.
- **Avoid deprecated tech:** use YAML pipelines (not classic), Ubuntu 24.04 / current images, and .NET 10 (LTS).

## Troubleshooting

| Symptom | Fix |
|---|---|
| `No agent found in pool ... which satisfies the specified demands: FABRIKAM_SDK_HOME` | The agent registered before the variable existed. Restart the container so it re-registers. |
| Run 2 is still `COLD` on Project1-Docker | You ran `down -v`, ticked *Force clean*, or another `checkout`/`workspace` setting is cleaning. |
| Run 2 is `COLD` on Project1-MDP | More than `gracePeriodTimeSpan` passed, or the pool is Stateless. |
| Pool deployment fails mentioning image access | The DevOpsInfrastructure role assignment is missing (step D2). |
| Pool deployment fails with quota errors | Request quota for **Standard DADSv5 family vCPUs** in that region, or change region. |
| Packer: `cannot find image version` / gallery errors | Stage 1 wasn't deployed, or the names in `variables.pkrvars.hcl` don't match. |

## What I verified, and what you verify

I built the .NET solution in a .NET 10 container and confirmed the `full-build` → `fully-incremental` → `partially-incremental` sequence, the 3 passing tests and the FAB001 failure without the SDK. I also built the Docker agent image and checked that the SDK is inside it, ran `packer validate` and `bicep build`/`lint` with no errors, and parsed all the YAML. I couldn't run `terraform validate` (the provider registry wasn't reachable from my sandbox) or deploy anything to Azure. Those are your checkpoints D2 to D5.
