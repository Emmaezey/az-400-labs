# AZ-400 Hands-on Lab, Project 3: Integrate Azure DevOps with SonarQube

> **Scenario (from the Contoso table):** *"Project3 will be integrated with SonarQube."*
>
> **What the exam wants you to know:** In Azure DevOps you integrate SonarQube by installing the **SonarQube extension from the Visual Studio Marketplace**, creating a **SonarQube service connection** (server URL + token), and adding the **Prepare → (build/test) → Analyze → Publish** tasks to the pipeline. The **quality gate** then decides whether the build may continue.

You will build all of it yourself: host SonarQube in Azure with **Bicep** or **Terraform** (or locally with **Docker**), analyse a small Python API, break the build with a failing quality gate, and repeat the same flow in **GitHub Actions**.

## How this lab meets Contoso's technical requirements

| Requirement | How the lab does it |
|---|---|
| **Use Azure resources whenever possible** | SonarQube runs on **Azure Container Instances**, deployed with Bicep or Terraform. Code is in **Azure Repos**, CI runs on **Microsoft-hosted agents** in Azure Pipelines. The local Docker option is only a free fallback for practice. |
| **Avoid deprecated technologies** | YAML pipelines (not classic editor), **`SonarQube*@8`** tasks (v7 and older are deprecated), `PublishCodeCoverageResults@2` (v1 is deprecated), `dotnet` scanner mode (not the old "MSBuild" naming), azurerm provider 4.x, a **workload identity federation** Azure service connection, and the current SonarQube Community Build image. |
| **Automate and minimise admin effort** | Infrastructure as code (`infra/`) plus an optional infra pipeline (`pipelines/infra-sonarqube.yml`). `scripts/configure-sonarqube.sh` sets up SonarQube through its Web API. `scripts/setup-azure-devops.sh` installs the extension and creates the service connection, pipeline and branch policy with the Azure DevOps CLI. The quality gate blocks bad code automatically, with no manual review step. |

**Time:** about 90 minutes. **Cost:** the Azure Container Instances option is roughly USD 0.15 to 0.20 per hour while running. Delete it at the end (step 10). The local Docker option is free.

---

## How we'll work through this together

You do each step yourself. Nothing is deployed for you. After each step there's a **✅ Checkpoint**. When you reach it, tell me in the thread what you saw, or paste the error if something went wrong, and we'll fix it before moving on.

**Progress tracker** (copy it into your notes and tick as you go):
- [ ] 0 Prerequisites
- [ ] 1 Deploy SonarQube in Azure
- [ ] 2 Configure SonarQube (gate + token)
- [ ] 3 Push code to Azure Repos
- [ ] 4 Install the extension
- [ ] 5 Create the service connection
- [ ] 6 Run the pipeline (gate passes)
- [ ] 7 Break the gate (build fails)
- [ ] 8 Branch policy
- [ ] 9 GitHub Actions
- [ ] 10 Clean up

## What's in this folder

```
project3-sonarqube/
├── README.md                         ← this guide
├── app/                              ← code under analysis (Flask inventory API)
│   ├── src/inventory/                   core.py (logic), api.py (HTTP)
│   ├── tests/                           pytest unit tests (100 % coverage to start)
│   ├── sonar-project.properties         scanner settings for GitHub Actions / local runs
│   ├── Dockerfile                       image built after the gate passes (reused in Project 4)
│   └── requirements*.txt, pytest.ini
├── infra/
│   ├── bicep/main.bicep (+ .bicepparam)  SonarQube + Postgres on Azure Container Instances
│   ├── terraform/*.tf                   same thing in Terraform (azurerm 4.x)
│   └── local/docker-compose.yml         free local option
├── pipelines/azure-pipelines.yml     ← Azure Pipelines YAML (Prepare/Analyze/Publish + gate)
├── pipelines/infra-sonarqube.yml     ← optional: deploys the Bicep template from a pipeline
├── .github/workflows/sonarqube.yml   ← GitHub Actions equivalent
└── scripts/
    ├── configure-sonarqube.sh        ← creates project, strict quality gate and token via Web API
    └── setup-azure-devops.sh         ← automates steps 4–8 with the Azure DevOps CLI
```

## Architecture

```
 Developer ──push/PR──▶ Azure Repos (Project3) ──trigger──▶ Azure Pipeline (Microsoft-hosted agent)
                                                          │ 1 SonarQubePrepare@8  (service connection sc-sonarqube)
                                                          │   pytest + coverage.xml
                                                          │ 2 SonarQubeAnalyze@8  ──upload report──▶ SonarQube server
                                                          │                         ◀─quality gate─┘ (ACI: sonarqube + postgres)
                                                          │ 3 SonarQubePublish@8  → gate shown on build summary
                                                          ▼
                                            gate green? ─ yes ─▶ Package stage (docker build)
                                                         └ no ──▶ pipeline fails, PR blocked by branch policy
```

---

## Step 0 – Prerequisites

| You need | Check |
|---|---|
| Azure subscription + Azure CLI 2.60+ | `az version`, then `az login` |
| Bicep CLI (comes with Azure CLI) | `az bicep upgrade` |
| Terraform 1.6+ (if you use option C) | `terraform version` |
| Docker Desktop (option A / local testing) | `docker version` |
| An Azure DevOps organization where you are Project Collection Admin (to install extensions) | https://dev.azure.com |
| A GitHub account (step 9) | |

Create the Azure DevOps project: **New project → Name `Project3` → Private → Git**.

✅ **Checkpoint 0:** `az account show` prints your subscription, and you can open `https://dev.azure.com/<org>/Project3`.

## Step 1 – Host SonarQube (pick ONE option)

Contoso's rule is *Azure resources whenever possible*, so **B (Bicep) or C (Terraform)** is the intended path. Option A is a free practice fallback only.

### Option A: Local Docker (free fallback, not Azure)
```bash
# Linux / WSL2 only: Elasticsearch inside SonarQube needs this
sudo sysctl -w vm.max_map_count=524288
cd infra/local
docker compose up -d
docker compose logs -f sonarqube   # wait for "SonarQube is operational"
```
Open http://localhost:9000.
⚠️ Microsoft-hosted agents can't reach `localhost`. With option A, either use a **self-hosted agent** on the same machine (a nice tie-in to Project 1) or expose the port with a tunnel. For the full lab, option B or C is simpler.

### Option B: Azure Container Instances with **Bicep** (recommended)
```bash
az group create -n rg-az400-project3-sonarqube -l eastus
export SONAR_DB_PASSWORD='<a strong password>'
# edit infra/bicep/main.bicepparam: set dnsLabel to something unique
az deployment group create \
  -g rg-az400-project3-sonarqube \
  --parameters infra/bicep/main.bicepparam \
  --query properties.outputs.sonarUrl.value -o tsv
```

### Option C: Azure Container Instances with **Terraform**
```bash
cd infra/terraform
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
terraform init
terraform plan -out tfplan
terraform apply tfplan
terraform output sonar_url
```

**Fully automated alternative:** commit the repo first (step 3), then create the pipeline `pipelines/infra-sonarqube.yml` with an Azure Resource Manager service connection `sc-azure` (**workload identity federation**) and a secret variable `SONAR_DB_PASSWORD`. Every change to `infra/bicep/` redeploys the server.

SonarQube takes **3 to 5 minutes** to start. Poll until it says `UP`:
```bash
curl -s http://<fqdn>:9000/api/system/status
```

✅ **Checkpoint 1:** the status call returns `"status":"UP"`, and the login page opens in your browser. Note the URL, you'll need it in steps 2, 5 and 9.

🧠 **Ask yourself:** why did we pick ACI instead of a VM? (Contoso's "Azure resources" and "minimise admin effort" rules: ACI has no OS to patch.)

> **Lab-grade notes, good to understand:** ACI can't change the kernel setting `vm.max_map_count`, so the template sets `SONAR_ES_BOOTSTRAP_CHECKS_DISABLE=true`. The Postgres sidecar has no persistent volume, so a restart wipes SonarQube's data. For production you'd use AKS or a VM, Azure Database for PostgreSQL, HTTPS in front, and Key Vault for secrets.

## Step 2 – Configure SonarQube

**Scripted (recommended):**
```bash
SONAR_URL=http://<fqdn>:9000 NEW_ADMIN_PASSWORD='<a strong password>' ./scripts/configure-sonarqube.sh
```
It changes the default `admin/admin` password, creates the project `az400-project3-inventory`, creates a quality gate **AZ400-Strict** and assigns it, and prints a **project analysis token**. Copy the token.

AZ400-Strict fails the gate when **new code** has:
| Metric | Fails when |
|---|---|
| Coverage | < 80 % |
| Duplicated lines | > 3 % |
| Issues (bugs, vulnerabilities, code smells) | > 0 |
| Security hotspots reviewed | < 100 % |

**Manual (to learn the UI):** log in as admin → **Projects → Create project → Local project** → key `az400-project3-inventory` → **Quality Gates → Create** → add the conditions above → **Projects → assign**. Then **My Account → Security → Generate token** (type *Project analysis token*).

✅ **Checkpoint 2:** in SonarQube, **Quality Gates → AZ400-Strict** lists 4 conditions and shows the project under *Projects*. Your token (starts with `sqp_`) is saved somewhere safe.

🧠 **Ask yourself:** what's the difference between a *quality gate* and a *quality profile*?

## Step 3 – Push the lab code to Azure Repos
```bash
cd project3-sonarqube
git init -b main
git add . && git commit -m "Project 3 SonarQube lab"
git remote add origin https://dev.azure.com/<org>/Project3/_git/Project3
git push -u origin main
```

✅ **Checkpoint 3:** **Repos → Files** in Project3 shows the `app`, `infra`, `pipelines` and `scripts` folders.

> ⚡ **Optional, once you've done steps 4–8 by hand at least once. Automate them in one go:** (after you have the token from step 2):
> ```bash
> az extension add --name azure-devops
> ORG=https://dev.azure.com/<org> PROJECT=Project3 SONAR_URL=http://<fqdn>:9000 SONAR_TOKEN=<token> \
>   ./scripts/setup-azure-devops.sh
> ```
> Still read steps 4–8 so you know what each piece is for. The exam asks about the concepts, not the script. If the script can't create the service connection, it tells you, and you add it in the UI as in step 5.

## Step 4 – Install the SonarQube extension
**Organization settings → Extensions → Browse marketplace** → search **"SonarQube"** (publisher **SonarSource**) → **Get it free** → choose your organization.
This adds the three tasks and the *SonarQube* service-connection type. Installing needs Project Collection Administrator rights (or a request an admin approves).

✅ **Checkpoint 4:** **Organization settings → Extensions → Installed** lists *SonarQube* by SonarSource.

> Use the **SonarQube** extension for a self-hosted SonarQube server (this lab). **SonarCloud / SonarQube Cloud** has its own extension and connection type.

## Step 5 – Create the service connection
**Project settings → Service connections → New → SonarQube**
- Server URL: `http://<fqdn>:9000`
- Token: the token from step 2
- Name: **`sc-sonarqube`** (the pipeline uses this name)
- Leave "Grant access to all pipelines" unchecked, and approve the pipeline the first time it runs. That's the secure practice the exam likes.

✅ **Checkpoint 5:** `sc-sonarqube` appears under Service connections. Opening it and choosing **Verify** succeeds.

## Step 6 – Create and run the pipeline
**Pipelines → New pipeline → Azure Repos Git → Project3 → Existing Azure Pipelines YAML file → `/pipelines/azure-pipelines.yml` → Run.**

Read through the YAML. The bits that matter:

| Task | Where | What it does |
|---|---|---|
| `SonarQubePrepare@8` | **before** build/test | Reads the service connection and sets the scanner properties (project key, sources, coverage path). `scannerMode` is `dotnet` for .NET, `other` for Maven/Gradle, `cli` for everything else. |
| pytest step | between | Produces `coverage.xml` and `test-results.xml`, which SonarQube imports |
| `SonarQubeAnalyze@8` | **after** build/test | Runs the scanner and uploads the report. With `sonar.qualitygate.wait=true` it waits for the gate and **fails the job when the gate fails**. |
| `SonarQubePublish@8` | last | Polls SonarQube and shows the quality gate on the **build summary** (Extensions tab) |

✅ **Checkpoint 6 / expected result:** both stages green, the build summary shows **Quality Gate: Passed**, and the SonarQube dashboard shows 100 % coverage.

## Step 7 – Break the quality gate (the important part)
Create a branch and add code that is badly covered and has a hard-coded secret:
```bash
git checkout -b feature/bad-code
cat >> app/src/inventory/core.py <<'PY'


DB_PASSWORD = "P@ssw0rd123"  # hard-coded credential -> security hotspot / issue


def legacy_price(price, kind):
    if kind == "a":
        return price * 0.9
    elif kind == "b":
        return price * 0.8
    elif kind == "c":
        return price * 0.7
    elif kind == "d":
        return price * 0.6
    else:
        return price
PY
git commit -am "Add untested legacy pricing" && git push -u origin feature/bad-code
```
Run the pipeline on the branch. In the Community Build, only `main` is analysed, so you can test by running the pipeline against the branch, or by merging into a throw-away copy of main.
✅ **Checkpoint 7 / expected:** *Run code analysis* fails with `QUALITY GATE STATUS: FAILED`, the **Package** stage is skipped, and SonarQube lists the failed conditions (coverage on new code, hotspot not reviewed, issues).

Fix it: delete the password, add tests for `legacy_price` (or remove it), push again, and watch the gate turn green.

## Step 8 – Enforce it with a branch policy
**Repos → Branches → `main` → ⋯ → Branch policies**
- **Build validation → +** → pipeline = this one, Trigger = Automatic, Policy requirement = **Required**
- Optional: **Require a minimum number of reviewers**

Now a PR into `main` can't complete unless the pipeline, and therefore the quality gate, passes.

✅ **Checkpoint 8:** open a PR from `feature/bad-code` into `main`. The policy runs the pipeline automatically, and **Complete** stays blocked until the gate is green.

> **Edition note:** **PR decoration** (SonarQube posting the gate status and comments directly on the Azure Repos PR) and **branch/PR analysis** need SonarQube **Developer Edition or higher**, or SonarQube Cloud. With the free Community Build, the **build-validation policy** gives you the same protection.

## Step 9 – Same thing in GitHub Actions
1. Create a GitHub repo and push the same folder.
2. **Settings → Secrets and variables → Actions → New repository secret**
   - `SONAR_TOKEN` = the token from step 2
   - `SONAR_HOST_URL` = `http://<fqdn>:9000`
3. The workflow `.github/workflows/sonarqube.yml` runs on push/PR. It uses `SonarSource/sonarqube-scan-action@v7`, which reads `app/sonar-project.properties`, and `-Dsonar.qualitygate.wait=true` makes the step fail on a red gate.
4. Protect `main`: **Settings → Branches (or Rulesets) → Require status checks → `analyze`**.

✅ **Checkpoint 9:** the **Actions** tab shows a green `sonarqube` run, and a PR with the bad code shows the `analyze` check failing.

| Azure Pipelines | GitHub Actions |
|---|---|
| Marketplace extension | Marketplace action `SonarSource/sonarqube-scan-action` |
| SonarQube service connection | `SONAR_TOKEN` + `SONAR_HOST_URL` secrets |
| Prepare / Analyze / Publish tasks | One scan step (properties file + args) |
| `sonar.qualitygate.wait=true` | Same, or the separate `SonarSource/sonarqube-quality-gate-action` |
| Branch policy, build validation | Branch protection / ruleset, required status check |

## Step 10 – Clean up
```bash
az group delete -n rg-az400-project3-sonarqube --yes --no-wait     # option B
cd infra/terraform && terraform destroy                             # option C
cd infra/local && docker compose down -v                            # option A
```
Also delete the service connection and revoke the token in SonarQube.

✅ **Checkpoint 10:** `az group exists -n rg-az400-project3-sonarqube` prints `false`. 🎉 Project 3 done. Next up is Project 4, which reuses this app's Dockerfile to push to Azure Container Registry.

---

## Exam cheat-sheet: SonarQube in AZ-400

- **How to integrate:** install the **SonarQube extension** from the **Visual Studio Marketplace**, then create a **SonarQube service connection**. On the "Contoso projects" question, Project 3's answer is the Marketplace **extension**.
- **Task order:** `Prepare Analysis Configuration` **before** the build → build & test → `Run Code Analysis` **after** the build → `Publish Quality Gate Result`.
- **Scanner modes:** `.NET` uses **dotnet** mode (the old *"Integrate with MSBuild"*): Prepare wraps `dotnet build`. **Maven/Gradle** uses **other** mode: the analysis runs inside the Maven/Gradle task (tick "Run SonarQube analysis"), so there's no separate Analyze task. **Everything else** uses **cli** mode.
- **Quality profile** = the *rules* used to find issues (per language). **Quality gate** = the *pass/fail conditions* on metrics (coverage, duplications, issues, hotspots). Don't confuse them.
- **Clean as You Code:** gates are evaluated on **new code** by default.
- **Breaking the build:** `sonar.qualitygate.wait=true`. Block merges with **branch policy → build validation**.
- **SonarQube** is self-hosted, so you run the server (VM, container, AKS) and need network reachability from agents, which might mean a self-hosted agent. **SonarQube Cloud (SonarCloud)** is SaaS, uses a different extension/connection, and is free for public repos.
- **Related static-analysis tools** in the exam: **GitHub Advanced Security / CodeQL** (code scanning, secret scanning, Dependabot), **Mend/WhiteSource** (open-source license and vulnerability scanning, *not* code quality), **OWASP ZAP** (dynamic, runtime scanning), **Microsoft Defender for DevOps**.

### Practice questions
1. *You need code-quality analysis and technical-debt tracking for a Java project built with Maven in Azure Pipelines. What do you install?* → The SonarQube (or SonarCloud) extension from the Marketplace, then enable "Run SonarQube analysis" in the Maven task.
2. *A pipeline must fail when SonarQube reports coverage below 80 % on new code. What do you configure?* → A quality-gate condition on Coverage on New Code < 80, plus `sonar.qualitygate.wait=true` (or a gate check) in the pipeline.
3. *Where does the "Prepare Analysis Configuration" task go for a .NET build?* → Before the `dotnet build` / VSBuild task.
4. *Which tool scans open-source components for license compliance?* → Mend (WhiteSource), not SonarQube.

### .NET variant (if you'd like to try `dotnet` mode)
```yaml
- task: SonarQubePrepare@8
  inputs:
    SonarQube: sc-sonarqube
    scannerMode: dotnet
    projectKey: az400-project3-dotnet
    extraProperties: |
      sonar.cs.opencover.reportsPaths=$(Agent.TempDirectory)/**/coverage.opencover.xml
- script: dotnet build --configuration Release
- script: dotnet test --collect:"XPlat Code Coverage" -- DataCollectionRunSettings.DataCollectors.DataCollector.Configuration.Format=opencover
- task: SonarQubeAnalyze@8
- task: SonarQubePublish@8
```
