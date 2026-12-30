# AZ-400 Hands-on Lab: Project 6 – Deploy only when active bugs = 0

> **Scenario (from the exam table):** *Project6 will provide support for build and deployment pipelines. Deployment will be allowed only if the number of current work items representing active software bugs is 0.*

## 1. Exam concept in one minute

| Question asks for… | Answer |
|---|---|
| Which feature blocks a deployment based on work item count? | **A release gate (pre-deployment gate) of type "Query Work Items"**: classic Release pipelines → Pre-deployment conditions → Gates |
| What does the gate evaluate? | A **saved, shared work item query**. It passes when the result count is between the **lower and upper thresholds**. Here: upper threshold = **0** |
| Other gate types worth knowing | Invoke Azure Function, Invoke REST API, Query Azure Monitor alerts, Check Azure Policy compliance |
| YAML equivalent | **Environment checks** (Approvals and checks). There is **no built-in "Query Work Items" check** on environments, so in YAML you either run the `queryWorkItems@0` task in an **agentless (server) job**, or add an **Invoke REST API** check that calls the WIQL API |
| Gate timing settings | *Delay before evaluation*, *Time between re-evaluation* (min 5 min), *Timeout* (max 15 days) |

Distractors you will see: *pre-deployment approvals* (a human, not a count), *branch policies* (PR quality, not deploy), *Azure Monitor alerts gate* (telemetry, not work items), *deployment groups* (that is Project 7).

## 2. What you build

```
            ┌────────┐   ┌──────────────────────────┐   ┌───────────────────────────────┐
 push to →  │ Build  │ → │ BugGate (agentless job)  │ → │ DeployProd (environment:      │ → App Service
   main     │ + test │   │ queryWorkItems@0, max 0  │   │ p6-production + checks)       │   (Bicep/TF)
            └────────┘   └──────────────────────────┘   └───────────────────────────────┘
                                   ▲                                   ▲
                       Shared Queries/Active Bugs           optional Invoke REST API check
                                                            (re-evaluates every 5 min)
```

| Path | What it is |
|---|---|
| `app/` | Dependency-free Node 20 web app with `/health`, unit tests (`node --test`) and an optional Dockerfile |
| `infra/bicep/` | Linux App Service plan + web app (`main.bicep`, `main.bicepparam`) |
| `infra/terraform/` | Same infrastructure in Terraform (azurerm 4.x) |
| `pipelines/azure-pipelines.yml` | Multi-stage YAML: Build → BugGate → DeployProd |
| `queries/active-bugs.wiql` | The WIQL behind the shared query |
| `scripts/setup-azdo.sh` | Creates the shared query, the environment and (optionally) a test bug through the REST API |
| `scripts/deploy-infra.sh` | Deploys the infra with Bicep (default) or Terraform |

## 3. Prerequisites

- An Azure DevOps organization and a new project, e.g. **Project6** (Agile or Scrum process. Basic has no *Bug* type; use *Issue* and edit the WIQL).
- An Azure subscription, Azure CLI (`az`), `jq`, and optionally Terraform ≥ 1.5.
- A PAT with **Work Items (Read & write)** and **Environment (Read & manage)** for the setup script.

## 4. Lab steps

### Step 1: Push the code
Create a Git repo in Project6 (Repos), then push this folder to `main`.

### Step 2: Provision the target (pick one)
```bash
az login
./scripts/deploy-infra.sh bicep        # or: ./scripts/deploy-infra.sh terraform
```
Note the `webAppName` output. F1 (free) is the default; if your region has no F1 quota, set `skuName`/`sku_name` to `B1`.

### Step 3: Service connection
Project settings → Service connections → **Azure Resource Manager** → *Workload identity federation (automatic)* → scope it to resource group `rg-az400-p6`, name it **`sc-az400-p6`**.

### Step 4: Shared query + environment
```bash
export AZDO_ORG=<org> AZDO_PROJECT=Project6 AZDO_PAT=<pat>
./scripts/setup-azdo.sh
```
It prints `bugQueryId`. (Manual way: Boards → Queries → New query → Work Item Type = Bug, State Not In Done/Closed/Resolved/Removed → **Save to Shared Queries** as "Active Bugs". The query ID is the GUID in its URL.)

> The query **must be shared**: the pipeline identity can't see *My Queries*.

### Step 5: Configure and create the pipeline
Edit the three variables at the top of `pipelines/azure-pipelines.yml` (`azureServiceConnection`, `webAppName`, `bugQueryId`). Then Pipelines → New pipeline → Azure Repos Git → *Existing YAML file* → `/pipelines/azure-pipelines.yml` → Run. The first run asks you to **permit** the service connection and environment.

### Step 6: Watch it pass (0 bugs)
Build → BugGate ✅ → DeployProd ✅. Open `https://<webAppName>.azurewebsites.net`.

### Step 7: Watch it block (1 bug)
```bash
./scripts/setup-azdo.sh --add-bug
```
Run the pipeline again. **BugGate fails** with a message that the query returned 1 item (above the upper threshold of 0), and DeployProd is skipped. Close the bug (State → Closed/Done), rerun, and it deploys again.

### Step 8 (optional): Make the environment wait instead of fail (Invoke REST API check)
A failing server job stops the run. A **check** instead keeps re-evaluating, like a classic gate.

1. Create a **Generic** service connection `sc-azdo-api`: Server URL `https://dev.azure.com/<org>/`, Username empty, Password = a PAT with *Work Items (Read)*.
2. Pipelines → Environments → **p6-production** → ⋮ → **Approvals and checks** → **+** → **Invoke REST API**:
   - Connection type: *Generic* → `sc-azdo-api`
   - Method: **GET**
   - URL suffix and parameters: `Project6/_apis/wit/wiql/<bugQueryId>?api-version=7.1`
   - Completion event: **ApiResponse**
   - Success criteria: `eq(length(root['workItems']), 0)`
   - Control options: Time between evaluations **5** minutes, Timeout e.g. **60** minutes
3. Add a bug and run. DeployProd shows *Waiting for checks*. Close the bug, and within 5 minutes the check passes and the deployment starts.

> If you use this, you can delete the BugGate stage so only the check enforces the rule. Check the success-criteria expression in the check's log the first time. The response shape is `{"queryType":"flat","workItems":[{"id":..}]}`.

### Step 9 (exam form): Classic release pipeline with a Query Work Items gate
This is the literal exam answer, so do it once:
1. Pipelines → **Releases** → New → *Empty job*. Artifact = the YAML build (`drop`).
2. Stage *Production* → **Pre-deployment conditions** (lightning icon) → enable **Gates** → **+ Add** → **Query Work Items**.
3. Query: *Shared Queries/Active Bugs*, **Upper threshold 0**, Lower threshold 0.
4. Evaluation options: delay 0, re-evaluate every 5 min, timeout 1 hour.
5. Add an *Azure Web App* deploy task to the stage and create a release. With an active bug the gate stays at *Evaluating gates* until it times out or the bug closes.

## 5. Self-check questions
1. Where do you configure a gate in a classic release? → *Pre-deployment (or post-deployment) conditions → Gates.*
2. Which thresholds make "deploy only if 0 active bugs"? → *Upper threshold 0 (lower 0).*
3. Why can't the query live in *My Queries*? → *The gate runs as the project build service, so it needs a shared query.*
4. In YAML, what job type runs `queryWorkItems@0`? → *An agentless job (`pool: server`).*
5. Gate vs. approval? → *Gates are automated signals; approvals are humans. Both can be used together, and gates can run before or after approvals.*

## 6. Clean up
```bash
az group delete -n rg-az400-p6 --yes --no-wait     # or: terraform destroy
```
Delete the environment, service connections and PAT when done.

## Notes
- The app tests ran locally (2/2 pass, Node 22). The Bicep, Terraform, pipeline and scripts were written against current docs but **not run against Azure** in this lab build. Expect to fix small things like region SKU availability.
- References: [Query Work Items task](https://learn.microsoft.com/azure/devops/pipelines/tasks/reference/query-work-items-v0), [Approvals and checks](https://learn.microsoft.com/azure/devops/pipelines/process/approvals), [Release gates](https://learn.microsoft.com/azure/devops/pipelines/release/deploy-using-approvals).
