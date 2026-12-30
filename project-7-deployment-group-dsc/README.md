# Project 7: Deployment group Group7 (Pool7) kept in desired state

> **Case study line:** *Project7 will contain a target deployment group named Group7 that maps to Pool7. Project7 will use Azure Automation State Configuration to maintain the desired state of the computers in Group7.*
>
> **Contoso requirements that apply:** use Azure resources whenever possible · avoid deprecated technologies · automate and minimize administrative effort.

You build this yourself, one step at a time. Each step ends with a **✅ Checkpoint**: tell me what you see there (or paste the error) and we move on together. Nothing in this folder deploys on its own.

The lab builds the whole thing for real: Pool7 and Group7 in Azure DevOps, Windows VMs in Azure that register into Group7, an Azure Automation account that keeps those VMs in desired state with DSC, a release that deploys a website to the group, and the **non-deprecated replacement** (Azure Machine Configuration) side by side.

---

## 1. The concepts the exam tests

| Term | Scope | Where in the portal | What it is |
|---|---|---|---|
| **Deployment pool** (`Pool7`) | Organization | Organization settings › Pipelines › Deployment pools | A set of target servers that can be shared across projects. |
| **Deployment group** (`Group7`) | Project | Project7 › Pipelines › Deployment groups | A project's view of target servers. When you create it you can **map it to an existing deployment pool**; that is "Group7 maps to Pool7". |
| **Deployment group agent** | Each server | `C:\azagent` on the VM | The Azure Pipelines agent configured with `--deploymentgroup`. It connects **outbound** over 443, so no inbound firewall rule is needed. |
| **Deployment group job** | Classic release | Release stage › Add a deployment group job | Runs the tasks **on** each target, with tags and "one at a time / N%" rollout. Deployment groups exist **only in Classic release pipelines**. |
| **Environment + VM resources** | Project, YAML | Pipelines › Environments | The YAML successor of deployment groups (`deployment:` job, `rolling` strategy). |
| **Azure Automation State Configuration** | Automation account | Automation account › State configuration (DSC) | A managed **DSC pull server**. You upload a `.ps1` configuration, **compile** it into a MOF node configuration, then **onboard** VMs as nodes. The LCM on each VM pulls and enforces it. |
| **LCM ConfigurationMode** | Node | DSC extension settings | `ApplyOnly`, `ApplyAndMonitor` (report drift) or `ApplyAndAutoCorrect` (fix drift). "Maintain the desired state" = **ApplyAndAutoCorrect**. |
| **Azure Machine Configuration** (formerly Guest Configuration) | Azure Policy | Machine Configuration / Policy › Compliance | The replacement. DSC v2 on PowerShell 7, packaged as a `.zip`, assigned through **Azure Policy** or a `guestConfigurationAssignment`. Works for Azure VMs and Arc servers. |

### The classic exam sequence for Project7

"You need to configure Azure Automation for the computers in Group7. Which actions, in order?"

1. **Create a DSC configuration file** (`.ps1`) → [`dsc/WebServerConfig.ps1`](dsc/WebServerConfig.ps1)
2. **Upload / import the configuration** to the Azure Automation account → `configurations` resource in `main.bicep`
3. **Compile** the configuration into a node configuration (MOF) → `compilationjobs` resource
4. **Onboard (register) the computers** as DSC nodes with that node configuration → DSC VM extension

Distractors you'll see: "Create a Group Policy", "Install the Custom Script Extension", "Create an Azure Policy initiative" (that's the Machine Configuration route, not Automation DSC), "Run Start-DscConfiguration locally" (push mode, not Azure Automation).

### How "avoid deprecated technologies" changes the answer

**Azure Automation State Configuration retires on 30 September 2027** ([Microsoft Learn](https://learn.microsoft.com/azure/automation/automation-dsc-overview)). Microsoft's [migration guide](https://learn.microsoft.com/azure/governance/machine-configuration/migrate-from-azure-automation) points to **Azure Machine Configuration**.

* **For the exam:** the case study *explicitly says* Project7 will use Azure Automation State Configuration, so answer the question as asked (the sequence above). The exam was written before the retirement notice, and an item never asks you to overrule a stated plan.
* **In real life under Contoso's rules:** "avoid deprecated technologies" + "use Azure resources" + "minimize admin effort" point to **Machine Configuration assigned by Azure Policy**. A policy assignment covers new VMs automatically (DeployIfNotExists + remediation), so nobody has to onboard nodes by hand. Section 5 does exactly that.
* The same reasoning applies to **deployment groups**: they still work and are not announced as retired, but they're Classic-only. The forward-looking choice is **YAML environments with VM resources** ([`pipelines/azure-pipelines-environment.yml`](pipelines/azure-pipelines-environment.yml)).

---

## 2. What gets built

```
 Azure DevOps (org)                          Azure (rg-p7-project7)
 ┌───────────────────────────┐               ┌────────────────────────────────────────┐
 │ Deployment pool  Pool7    │◄── agents ────│  p7-vm1  (Windows Server 2022)         │
 │   ▲ mapped by poolId      │   (outbound)  │  p7-vm2   ├ Azure Pipelines agent      │
 │ Project7                  │               │           │   (--deploymentgroup)      │
 │   Deployment group Group7 │               │           ├ DSC extension  ──┐ pull    │
 │   Build pipeline (CI)     │               │           └ (opt) Machine    │ every   │
 │   Classic release ────────┼─ deploy job ─►│               Config ext     │ 15-30m  │
 └───────────────────────────┘               │                              ▼         │
                                             │  Automation account: WebServerConfig   │
                                             │     .ps1 → compile → .localhost MOF    │
                                             └────────────────────────────────────────┘
```

| Path | Purpose |
|---|---|
| `scripts/create-pool-and-group.sh` | REST calls that create **Pool7** (deployment pool) and **Group7** mapped to it |
| `infra/bicep/main.bicep` (+ `.bicepparam`) | VNet/NSG, N Windows VMs, Automation account, DSC config + compile, DSC extension, agent Run Command, optional Machine Config prerequisites |
| `infra/terraform/*.tf` | The same stack in Terraform (`azurerm` + `azapi` for the compile job) |
| `dsc/WebServerConfig.ps1` | DSC v1 configuration: IIS, ASP.NET, W3SVC running, deploy folder, marker file, SMB1 removed, registry tag |
| `scripts/register-deployment-agent.ps1` | Runs on each VM: downloads the agent, `config.cmd --deploymentgroup` into Group7 with tags |
| `app/` | The site and `deploy.ps1` that the deployment group job runs on each target |
| `pipelines/azure-pipelines-build.yml` | CI build that publishes the `webapp` artifact |
| `pipelines/azure-pipelines-infra.yml` | Azure DevOps YAML: what-if → approval → deploy Bicep → report DSC compliance |
| `pipelines/azure-pipelines-environment.yml` | YAML equivalent of a deployment group (environment + rolling strategy) |
| `machine-configuration/` | DSC v2 config, package/publish/Policy script, and a direct `assignment.bicep` |
| `.github/workflows/project7-infra.yml` | GitHub Actions (OIDC) to deploy the infra and, optionally, Machine Configuration |

---

## 3. Prerequisites

* Azure subscription where you can create resources and policy assignments (Owner or Contributor + User Access Administrator on the resource group).
* Azure DevOps organization with a project named **Project7**.
* Tools: Azure CLI (2.60+, includes Bicep) **or** Terraform 1.6+, `jq`, PowerShell 7 (for Section 5).
* A **PAT** with scope *Deployment Groups (Read & manage)* (+ *Project and Team: Read* for the script). Give it a 7-day expiry and revoke it at the end.

**Cost:** 2 × B2s Windows VMs + 2 Standard public IPs ≈ US$3–4 per day. Automation DSC is free for Azure VMs. **Delete the resource group when you're done** (Section 8).

---

## 4. Lab steps (exam path: Automation State Configuration)

### Step 1: Create Pool7 and Group7

```bash
export AZDO_ORG_URL=https://dev.azure.com/<yourorg>
export AZDO_PROJECT=Project7
export AZDO_PAT=<pat>
./scripts/create-pool-and-group.sh
```

Check both places: **Organization settings › Deployment pools › Pool7** and **Project7 › Pipelines › Deployment groups › Group7**. Open Pool7: it lists Project7 under "Deployment groups" in the project.

> Portal alternative (try it once by hand, it's how the exam pictures it): Organization settings › Deployment pools › **Add pool** › name `Pool7`, then tick **Auto-provision this deployment pool in selected projects** › Project7. Rename the auto-created group to `Group7`, or create Group7 in the project and pick Pool7. Both give the same mapping.

**✅ Checkpoint 1:** Pool7 is listed under Organization settings, and Group7 in Project7 shows Pool7 as its pool.

### Step 2: Deploy the infrastructure

**Bicep**

```bash
export P7_ADMIN_PASSWORD='<strong password>'
export P7_MY_IP_CIDR="$(curl -s https://api.ipify.org)/32"
az group create -n rg-p7-project7 -l eastus2
az deployment group create -g rg-p7-project7 \
  -f infra/bicep/main.bicep -p infra/bicep/main.bicepparam
```

**or Terraform**

```bash
cd infra/terraform
export ARM_SUBSCRIPTION_ID=<sub id>
export TF_VAR_admin_password='<strong password>' TF_VAR_azdo_pat="$AZDO_PAT"
cp terraform.tfvars.example terraform.tfvars   # edit IP + org
terraform init && terraform apply
```

Run `az deployment group what-if` with the same arguments first and read what it will create.

Takes ~15 minutes. In order it: builds the VMs → uploads and compiles `WebServerConfig` → installs the DSC extension (registers each VM as a node in **ApplyAndAutoCorrect** mode) → runs the agent registration on each VM.

### Step 3: Verify DSC

Portal › Automation account › **State configuration (DSC)**:

* **Configurations** tab: `WebServerConfig`, compiled.
* **Compiled configurations**: `WebServerConfig.localhost`.
* **Nodes**: `p7-vm1`, `p7-vm2` → status **Compliant** (first run may show *In progress*; IIS install can take ~5 minutes).

```powershell
Get-AzAutomationDscNode -ResourceGroupName rg-p7-project7 -AutomationAccountName <name> |
  Format-Table Name, NodeConfigurationName, Status, LastSeen
```

Browse `http://<vm fqdn>/dsc.txt`: the file DSC created.

**✅ Checkpoint 2–3:** the deployment succeeded, both nodes are **Compliant**, and `dsc.txt` loads in the browser.

### Step 4: Verify the deployment group

Project7 › Deployment groups › **Group7 › Targets**: both VMs **Online**, tagged `web`, `dsc`, `vm1`/`vm2`. Pool7 shows the same agents (the pool is where the agents really live; the group is the project's window onto them).

**✅ Checkpoint 4:** two Online targets in Group7 with tags.

### Step 5: Build and release to Group7 (Classic, because deployment groups are Classic-only)

1. Push this folder to an Azure Repos (or GitHub) repo in Project7.
2. **Pipelines › New pipeline** → existing YAML → `pipelines/azure-pipelines-build.yml`. Run it once; you get artifact **webapp**.
3. **Pipelines › Releases › New › Empty job**.
   * **Artifacts:** add the build pipeline; turn on the continuous deployment trigger.
   * **Stage 1 › Tasks:** delete the default *Agent job*, click **⋯ › Add a deployment group job**.
     * Deployment group: **Group7**
     * Required tags: `web`
     * Targets to deploy to in parallel: **One target at a time** (try *Multiple: 50%* later)
   * Add a **PowerShell** task: File path `$(System.DefaultWorkingDirectory)/_<build>/webapp/deploy.ps1`, Arguments `-Source "$(System.DefaultWorkingDirectory)/_<build>/webapp/site"`.
   * (Optional) Pre-deployment approval on the stage.
4. Create a release. Watch it run on vm1, then vm2. Browse `http://<vm fqdn>/app/`: you see the server name and build number.

**✅ Checkpoint 5:** the release log shows vm1 then vm2, and both URLs show the page.

### Step 6: Prove "maintain the desired state" (drift)

RDP to `p7-vm1` and break it:

```powershell
Stop-Service W3SVC
Set-Service W3SVC -StartupType Disabled
Remove-Item C:\inetpub\wwwroot\dsc.txt
```

The site goes down. Within `ConfigurationModeFrequencyMins` (15 min) the LCM puts it back. Don't want to wait?

```powershell
Update-DscConfiguration -Wait -Verbose     # pull + apply now
Get-DscConfigurationStatus                  # shows what was corrected
```

Now change `ConfigurationMode` to `ApplyAndMonitor` in the Bicep, redeploy, break it again: the node turns **Not compliant** in the portal but nothing is fixed. That difference is a favourite exam question.

**✅ Checkpoint 6:** you saw DSC repair the service and recreate `dsc.txt` on its own.

### Step 7: Change the desired state through the pipeline

Edit `dsc/WebServerConfig.ps1` (e.g. add `WindowsFeature WebSockets { Name = 'Web-WebSockets'; Ensure = 'Present' }`), run `pipelines/azure-pipelines-infra.yml` (or redeploy Bicep). A new compile job is created (`compileJobName` defaults to `newGuid()`), and every node picks it up at its next refresh (30 min). This is configuration as code: the pipeline owns the desired state, DSC owns enforcement.

---

## 5. Lab steps (non-deprecated path: Azure Machine Configuration)

The VMs already have what Machine Configuration needs when `enableMachineConfiguration = true` (the default): a **system-assigned managed identity** and the **AzurePolicyforWindows** extension.

### Option A: Azure Policy (meets "automate, minimize admin effort")

On Windows, PowerShell 7:

```powershell
Install-Module Az, GuestConfiguration, PSDscResources -Scope CurrentUser
Install-Module PSDesiredStateConfiguration -RequiredVersion 2.0.7 -Scope CurrentUser
Connect-AzAccount
./machine-configuration/build-and-assign.ps1 -ResourceGroupName rg-p7-project7 -StorageAccountName p7mc<unique>
```

It compiles [`WebServerMC.ps1`](machine-configuration/WebServerMC.ps1) → packages it (`AuditAndSet`) → uploads it to private blob storage → creates a **DeployIfNotExists** policy in `ApplyAndAutoCorrect` mode → assigns it to the resource group → grants the assignment's identity *Guest Configuration Resource Contributor* → starts remediation.

Check **Portal › Machine Configuration** (or **Policy › Compliance**). Any VM you add to the resource group later is covered automatically: no onboarding step, which is exactly why this wins on "minimize administrative effort".

**✅ Checkpoint 7:** both VMs show **Compliant** for `WebServerMC` in Machine Configuration.

### Option B: Direct assignment with Bicep

```bash
az deployment group create -g rg-p7-project7 -f machine-configuration/assignment.bicep \
  -p contentUri='<SAS URL>' contentHash='<SHA256 printed by the script>'
```

### Automation DSC vs Machine Configuration, side by side

| | Automation State Configuration | Machine Configuration |
|---|---|---|
| Status | **Retires 30 Sep 2027** | Current, recommended |
| Engine | DSC v1, Windows PowerShell 5.1 | DSC v2, PowerShell 7 (Windows + Linux) |
| Resources | In-box `PSDesiredStateConfiguration` | `PSDscResources` and other v2-compatible modules |
| Delivery | Pull server in an Automation account | `.zip` package in storage, referenced by URI + SHA256 |
| Onboarding | DSC extension / `Register-AzAutomationDscNode` per VM | Azure Policy (DeployIfNotExists) or `guestConfigurationAssignment` |
| Reporting | Automation account › Nodes | Azure Policy compliance + Resource Graph |
| Drift correction | LCM `ApplyAndAutoCorrect` | Assignment type `ApplyAndAutoCorrect` |

---

## 6. Run it from pipelines instead of your laptop

* **Azure DevOps:** create an ARM service connection `sc-project7` (workload identity federation), a variable group `project7-secrets` (`adminPassword`, `myIpCidr`, `azdoPat` as secrets), an environment `project7-infra` with an approval, then run [`pipelines/azure-pipelines-infra.yml`](pipelines/azure-pipelines-infra.yml).
* **GitHub Actions:** move `.github/` to the repo root, set vars `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `P7_MY_IP_CIDR`, `AZDO_ORG_URL`, `P7_MC_STORAGE` and secrets `P7_ADMIN_PASSWORD`, `AZDO_PAT`, add a federated credential for the repo's `project7` environment, then run **project7-infra** and pick `automation-dsc` or `machine-configuration`.
* **YAML instead of a deployment group:** register the VMs in an environment `Group7-env` (Pipelines › Environments › New › Virtual machines, run the generated script on each VM, tag `web`) and run [`pipelines/azure-pipelines-environment.yml`](pipelines/azure-pipelines-environment.yml). Note `deployment:` + `rolling: maxParallel: 1`: that is the YAML version of "one target at a time".

---

## 7. Troubleshooting

| Symptom | Fix |
|---|---|
| DSC extension fails with "node configuration not found" | The compile job hadn't finished. Wait until *Compiled configurations* shows it, then redeploy (a new `compileJobName` is generated each time). |
| Node stuck *In progress* / *Failed* | RDP: `Get-DscConfigurationStatus -All`, Event Viewer › Applications and Services › Microsoft › Windows › Desired State Configuration. |
| Agent never appears in Group7 | Portal › VM › Run command history for `register-deployment-agent`. Usually the PAT scope, the project name, or the VM lacks outbound internet. |
| `config.cmd` says the group doesn't exist | Run Step 1 first; names are case-sensitive in the script. |
| Machine Configuration shows *Pending* | Needs managed identity + extension, plus up to 30 min for first evaluation. Check `C:\ProgramData\GuestConfig\gc_agent_logs`. |

---

## 8. Clean up

```bash
az group delete -n rg-p7-project7 --yes --no-wait        # or: terraform destroy
```

Then in Azure DevOps delete Group7 (Project7) and Pool7 (Organization settings), delete the policy definition `project7-group7-webserver-mc` if you created it, and **revoke the PAT**.

---

## 9. Self-check questions

1. Group7 is in Project7; where do you create Pool7, and why can another project use the same machines? *(Org-level deployment pool; another project creates its own group mapped to Pool7.)*
2. Can a YAML pipeline target Group7? *(No. Deployment groups are Classic-only; YAML uses environments with VM resources.)*
3. Put these in order: compile, onboard nodes, create .ps1, import to Automation. *(Create → import → compile → onboard.)*
4. Which LCM mode fixes drift without human action? *(ApplyAndAutoCorrect.)*
5. Contoso says "avoid deprecated technologies". What would you recommend instead of Automation DSC today, and how is it assigned at scale? *(Azure Machine Configuration, assigned via Azure Policy DeployIfNotExists with remediation.)*
6. Does the deployment group agent need an inbound port? *(No. It polls Azure DevOps outbound over HTTPS 443.)*

> Not validated by running here: no Azure subscription or Bicep/Terraform CLI was available while writing this lab. Run `az bicep build -f infra/bicep/main.bicep` and `terraform validate` before your first deploy.
