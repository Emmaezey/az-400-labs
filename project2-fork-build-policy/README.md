# AZ-400 Lab, Project 2: Fork workflow with an automatic build policy

A hands-on, step-by-step guide. You do every step yourself. Each phase ends with a **✅ Checkpoint**: when you reach one, tell Claude "Checkpoint N done" (or paste the error you got) and we'll check it together before moving on.

---

## The scenario

From the Contoso case study:

> **Project2** will use an automatic build policy. A small team of developers named **Team2** will work independently on changes to the project. The Team2 members will not have permissions to Project2.

Contoso's technical requirements for Project2:

1. Implement a code flow strategy that will **enable Team2 to submit pull requests** for Project2.
2. **Enable Team2 to work independently on changes to a copy** of Project2.
3. Ensure that **any intermediary changes performed by Team2 on a copy of Project2 are subject to the same restrictions as the build policy of Project2**.
4. Whenever possible, **implement automation and minimize administrative effort**.
5. Avoid deprecated technologies. Use Azure resources whenever possible.

## The exam concept

| Requirement | What meets it | Where in this lab |
| --- | --- | --- |
| Team2 has no permissions to Project2 but must submit PRs | **Forking workflow**: Team2 forks the repo, opens a **pull request from the fork** | Phases 5 and 7 |
| Work independently on a copy | The **fork** in Team2's own project | Phase 5 |
| "Automatic build policy" | **Branch policy → Build validation**, trigger *Automatic*, *Required* | Phase 3 |
| Intermediary changes on the copy get the same restrictions | Forks **do not inherit branch policies**, so the **same pipeline template + the same build validation policy** are applied to the fork, and Team2 can't edit them | Phase 6 |
| Automation, minimal admin effort | The whole setup as code: **Terraform** (`azuredevops` provider) or the **az devops CLI** | Phase 8 |

**Exam answer:** use a **fork** (forking workflow) with pull requests and a build validation branch policy.

Why the other options are wrong:

- **Feature branches:** they live inside Project2's repo, so Team2 would need Contribute rights there.
- **Trunk-based / centralized:** same problem, and there's no PR gate for the build policy.
- **Gitflow:** a branching model, not a permissions model. It still assumes push access.

> **One nuance:** "no permissions" really means **no write permissions**. To fork and open a PR, Team2 still needs *Read* on the repo and *Contribute to pull requests*. In this lab you grant exactly that and explicitly **Deny** Contribute, Create branch and Force push. In Phase 7 you'll prove the push really fails.

## What you'll end up with

```
Azure DevOps organization
├── Project2  (upstream, protected)
│   ├── repo     inventory-api
│   ├── pipeline inventory-api-ci        → pipelines/pr-validation.yml
│   └── main:    build validation (Automatic, Required) + 1 reviewer
│
└── Team2-Sandbox  (Team2's own project)
    ├── group    Team2                   → Contributors here, minimal rights upstream
    ├── repo     inventory-api-fork      → fork of Project2/inventory-api
    ├── pipeline inventory-api-fork-ci   → pipelines/fork-validation.yml (every branch)
    └── main:    the SAME build validation + reviewer policy, Team2 can't edit it

Both pipelines "extend" pipelines/templates/validation.yml: one definition of the checks.
```

## Files in this folder

| Path | What it is |
| --- | --- |
| `app/` | Small Flask API, pytest tests, `Dockerfile` |
| `pipelines/templates/validation.yml` | **The checks**, defined once: lint, unit tests, coverage, Docker build, container smoke test |
| `pipelines/pr-validation.yml` | Project2's pipeline: CI on `main`, used by the build policy |
| `pipelines/fork-validation.yml` | Team2's fork pipeline: runs on **every** branch push, same template |
| `terraform/` | Phase 8: the whole setup as code |
| `scripts/setup-azdo.sh`, `scripts/cleanup-azdo.sh` | Phase 8 alternative: az devops CLI |
| `.github/workflows/pr-validation.yml`, `github/setup-github.sh` | Phase 9: the GitHub version |

---

## Phase 0: Prerequisites (≈15 min)

1. An Azure DevOps organization where you're **Project Collection Administrator**. A new, free org is ideal: <https://aex.dev.azure.com>. Call it something like `contoso-az400-<you>`.
2. **Two identities:**
   - **Admin** (you): owns Project2.
   - **Team2 developer:** a second Microsoft account or Entra ID user. Use a private/incognito browser window for this one throughout the lab.
3. **Hosted build minutes.** Brand-new orgs sometimes have no free Microsoft-hosted parallel job. Check **Organization settings → Pipelines → Parallel jobs**. If *Microsoft-hosted* shows 0, request the free grant at <https://aka.ms/azpipelines-parallelism-request> (takes a few business days) or register a self-hosted agent.
4. On your machine: `git`, plus `az` with `az extension add --name azure-devops`. Terraform ≥ 1.6 for Phase 8.
5. Copy this lab folder to your machine. Every path below is relative to it.

**✅ Checkpoint 0:** you can sign in to the org as both identities, and Parallel jobs shows at least 1 Microsoft-hosted (or you have a self-hosted agent).

---

## Phase 1: Create Project2 and push the code (≈10 min, as Admin)

1. **Organization home → + New project**
   - Name: `Project2`, Visibility: **Private**, Advanced: Git + Agile → **Create**.
2. **Repos → Files**. The default repo is named `Project2`. Use the repo dropdown at the top → **New repository** → name `inventory-api`, **untick "Add a README"** → **Create**.
3. Copy the clone URL it shows, then from the lab folder:

   ```bash
   mkdir ~/p2 && cp -r app pipelines .gitignore README.md ~/p2/ && cd ~/p2
   git init -b main
   git add . && git commit -m "Seed inventory-api"
   git remote add origin https://<org>@dev.azure.com/<org>/Project2/_git/inventory-api
   git push -u origin main
   ```

   When git asks for a password, use **Generate Git credentials** on the clone dialog, or a PAT.

**✅ Checkpoint 1:** in Repos → Files you see `app/`, `pipelines/` (including `templates/validation.yml`) on branch `main`.

---

## Phase 2: Create the pipeline (≈10 min, as Admin)

1. **Pipelines → New pipeline → Azure Repos Git → inventory-api → Existing Azure Pipelines YAML file**.
2. Branch `main`, path **`/pipelines/pr-validation.yml`** → **Continue → Run**.
3. While it runs, open `pipelines/templates/validation.yml` and read it. Notice `pr-validation.yml` contains almost nothing: it `extends` the template. That's how one definition of "the build policy's checks" gets reused by the fork in Phase 6.
4. After the run, **⋯ → Rename/move** → name it **`inventory-api-ci`**.

**✅ Checkpoint 2:** the run is green, both stages (`Test`, `Container`) passed, the **Tests** tab shows 3 passed, and the step *"Show where this build came from"* printed `Build reason: IndividualCI` (or `Manual`).

---

## Phase 3: Add the automatic build policy (≈5 min, as Admin)

1. **Repos → Branches** → on `main` click **⋯ → Branch policies**.
2. **Require a minimum number of reviewers:** On. Minimum **1**. Untick *Allow requestors to approve their own changes*. Tick *When new changes are pushed: Reset all approval votes*.
3. **Build Validation → +**
   - Build pipeline: **inventory-api-ci**
   - Trigger: **Automatic (whenever the source branch is updated)** ← this is the "automatic build policy"
   - Policy requirement: **Required**
   - Build expiration: **After 720 minutes (12 hours) if main has been updated**
   - Display name: `PR build must pass` → **Save**

> **Why the YAML has no `pr:` section:** for Azure Repos Git, the YAML `pr:` trigger is ignored. PR builds come from this branch policy.

**✅ Checkpoint 3:** try `git push` straight to `main` as Admin from `~/p2`. It's rejected with *TF402455: Pushes to this branch are not permitted; you must use a pull request*. Main is now protected for everyone.

---

## Phase 4: Create Team2 with minimal rights (≈15 min, as Admin)

**4.1 Team2's own project.** **+ New project** → `Team2-Sandbox`, Private.

**4.2 The Team2 user.** **Organization settings → Users → Add users** → Team2 developer's email, Access level **Basic**, add to project **Team2-Sandbox**, group **Contributors**.

**4.3 The Team2 group.** **Team2-Sandbox → Project settings → Permissions → New group** → name `Team2` → add the Team2 user. Then open the **Contributors** group → **Members → Add** → `Team2`.

**4.4 Team2 can see Project2 (and nothing more).** **Project2 → Project settings → Permissions → Users** won't list Team2 yet, so:
   - **Project2 → Project settings → Permissions** → search box → type `[Team2-Sandbox]\Team2` → select it → set **View project-level information = Allow**.
   - If the search doesn't find the group, fall back to adding `[Team2-Sandbox]\Team2` to **Project2 → Readers** (that gives Read on all Project2 repos, which is still no write access), and continue with 4.5.

**4.5 Repo permissions for Team2 in Project2.** **Project2 → Project settings → Repositories → inventory-api → Security** → **+** → add `[Team2-Sandbox]\Team2` and set:

| Permission | Value | Why |
| --- | --- | --- |
| Read | **Allow** | to fork and see the target |
| Contribute to pull requests | **Allow** | to open the PR from the fork |
| Contribute | **Deny** | can't push to Project2 |
| Create branch | **Deny** | can't create branches in Project2 |
| Force push | **Deny** | can't rewrite history |

**4.6 Let Team2 see their PR's build.** **Project2 → Pipelines → inventory-api-ci → ⋯ → Manage security** → add `[Team2-Sandbox]\Team2` → **View builds = Allow**.

> Deny always beats Allow. Even if someone later adds Team2 to a broader group, the explicit Deny on Contribute still holds.

**✅ Checkpoint 4:** sign in as the Team2 user. You can open Project2 → Repos → inventory-api and read files, but there's no edit button that lets you commit, and Project2's Boards/Pipelines admin areas are not available.

---

## Phase 5: Team2 forks the repo (≈5 min, as Team2)

1. In the Team2 window: **Project2 → Repos → inventory-api → ⋯ (top right) → Fork**.
2. Name: `inventory-api-fork`, Project: **Team2-Sandbox**, Branches: **Only the default branch** → **Fork**.

> Azure Repos forks must be in the **same organization**, but can be in a **different project**. That's exactly what lets Team2 "work independently on a copy".

**✅ Checkpoint 5:** Team2-Sandbox → Repos shows `inventory-api-fork`, with a "Forked from Project2/inventory-api" note at the top.

---

## Phase 6: Give the fork the same build policy (≈15 min, as Admin)

This is the requirement most people miss: **branch policies are not copied to forks.** Right now Team2 can push anything to their fork's `main` with no checks at all. You'll fix that.

**6.1 The fork pipeline.** **Team2-Sandbox → Pipelines → New pipeline → Azure Repos Git → inventory-api-fork → Existing YAML file** → path **`/pipelines/fork-validation.yml`** → **Run**. Rename it **`inventory-api-fork-ci`**.

Read `fork-validation.yml`: it triggers on **every branch** (`include: ['*']`), so every intermediary push Team2 makes is validated, and it `extends` the **same** `templates/validation.yml` as Project2.

**6.2 The same branch policies on the fork's main.** **Team2-Sandbox → Repos → Branches → main → Branch policies**, and set exactly what you set in Phase 3:
   - Minimum reviewers 1, requestor can't approve, reset votes on push.
   - Build validation: `inventory-api-fork-ci`, **Automatic**, **Required**, expire after **720 minutes**.

**6.3 Team2 can't switch it off.** **Team2-Sandbox → Project settings → Repositories → inventory-api-fork → Security → Team2** and set **Deny** on:
   - Edit policies
   - Bypass policies when completing pull requests
   - Bypass policies when pushing

**✅ Checkpoint 6:** the fork pipeline's first run is green, and as Team2 the fork's `main` → Branch policies page is read-only.

> Doing Phase 6 by hand for every new fork is admin effort, and the settings can drift from Project2's. Phase 8 fixes both by making it code.

---

## Phase 7: Run the Team2 workflow end to end (≈30 min)

Everything here is **as Team2** unless it says otherwise.

**7.1 Prove Team2 can't push to Project2.**

```bash
git clone https://dev.azure.com/<org>/Project2/_git/inventory-api upstream-test
cd upstream-test
git checkout -b sneaky && git push -u origin sneaky
# Expected: TF401027: You need the Git 'CreateBranch' permission to perform this action.
cd .. && rm -rf upstream-test
```

**7.2 Clone the fork and make an intermediary change.**

```bash
git clone https://dev.azure.com/<org>/Team2-Sandbox/_git/inventory-api-fork
cd inventory-api-fork
git checkout -b feature/item-count
```

Add to `app/app.py`, above the `if __name__` line:

```python
@app.get("/api/count")
def count():
    return jsonify(total=sum(INVENTORY.values()))
```

Add to `app/tests/test_app.py`:

```python
def test_count():
    r = client().get("/api/count")
    assert r.get_json() == {"total": 19}
```

```bash
git commit -am "Add item count endpoint"
git push -u origin feature/item-count
```

**7.3 Watch the intermediary push get validated.** Team2-Sandbox → Pipelines → `inventory-api-fork-ci`: a run for `feature/item-count` started on its own. That's requirement 3 in action: even before any PR, the change faces the same checks as Project2.

**7.4 Break it on purpose.** In `app/app.py` change `status="ok"` to `status="okay"`, commit, push. The fork run **fails** at *Run unit tests*. Revert it (`git revert HEAD && git push`) and the next run is green.

**7.5 PR inside the fork (optional but worth it).** Team2-Sandbox → Repos → Pull requests → **New** → `feature/item-count` → fork's `main`. The fork's build policy runs automatically, and you can't approve your own PR. This shows the fork's main is held to the same rules.

**7.6 PR back to Project2.** In the fork: **Pull requests → New pull request**. On the right, set the **target** repo to **Project2/inventory-api**, branch `main`. Source: fork `feature/item-count`. **Create**.

**7.7 Watch Project2's automatic build policy fire.** On the PR's Overview: *"1 required check"*, `inventory-api-ci` queued without anyone clicking anything. Open the run: *"Show where this build came from"* prints `Build reason: PullRequest` and the fork's URL as the source repo.

**7.8 Approve and complete, as Admin.** Switch windows. Open the PR in Project2, **Approve**, **Complete** (squash merge). The CI trigger then runs `inventory-api-ci` on `main`.

**7.9 Sync the fork, as Team2.**

```bash
git remote add upstream https://dev.azure.com/<org>/Project2/_git/inventory-api
git checkout main && git fetch upstream && git merge upstream/main
```

Pushing that to the fork's `main` is blocked by the fork's own policy, so do it the policy-compliant way: push to a branch (`git checkout -b sync/upstream && git push -u origin sync/upstream`) and PR it into the fork's `main`.

**✅ Checkpoint 7:** `/api/count` is in Project2's `main`, you saw a failed build block a change in the fork, and you saw Project2's policy run on a PR from the fork.

---

## Phase 8: Automate it (requirement 4: minimize admin effort)

You've done it by hand once, so you know what each setting means. Now do the whole thing as code. Use **new project names** so you don't collide with Phases 1–7 (or run the cleanup at the end first).

Create a PAT for Admin: **User settings → Personal access tokens → New**, short expiry, *Full access* (it's a throwaway lab org).

### Option A: Terraform (recommended)

```bash
cd terraform
export AZDO_ORG_SERVICE_URL="https://dev.azure.com/<org>"
export AZDO_PERSONAL_ACCESS_TOKEN="<PAT>"
cp terraform.tfvars.example terraform.tfvars
# edit: upstream_project_name = "Project2-tf", team2_project_name = "Team2-Sandbox-tf",
#       team2_members = ["<team2 email>"]
terraform init
terraform plan
terraform apply -parallelism=1   # 1 = the seed commits don't race each other on main
```

Before you apply, read `main.tf` and find:

- `locals.build_policy`: **one** definition of the build policy, used by **both** `azuredevops_branch_policy_build_validation.main` (Project2) and `.fork_main` (fork). Change it once, both change. That's requirement 3 made drift-proof.
- `azuredevops_git_repository.fork`: `init_type = "Fork"` + `parent_repository_id`.
- `azuredevops_git_permissions.team2_on_upstream_repo`: the Phase 4.5 table as code.
- `azuredevops_git_permissions.team2_cannot_edit_fork_policies`: Phase 6.3 as code.

### Option B: az devops CLI

```bash
export ORG_URL="https://dev.azure.com/<org>"
export AZURE_DEVOPS_EXT_PAT="<PAT>"
UPSTREAM_PROJECT=Project2-cli TEAM2_PROJECT=Team2-Sandbox-cli \
TEAM2_MEMBERS="<team2 email>" ./scripts/setup-azdo.sh
```

Read the script top to bottom first. Note `apply_build_policy` is one function called for both repos, and the fork is created with the REST API because the CLI has no fork command.

**✅ Checkpoint 8:** `terraform plan` run a second time shows **No changes**, and the new projects' branch policy pages match what you built by hand.

---

## Phase 9 (optional): The same pattern on GitHub

```bash
gh auth login
./github/setup-github.sh <your-github-user>
```

This makes a public repo with a **ruleset** on `main`: require a PR, 1 approval, and the `validate` check from `.github/workflows/pr-validation.yml`.

From a **second GitHub account** (Team2):

1. Fork the repo. In the fork, **Actions tab → enable workflows**. The workflow triggers on `push` to **all branches**, so every intermediary push in the fork runs the same checks (requirement 3).
2. Make the `/api/count` change on a branch, push, and watch it run in the fork.
3. Open a PR to the upstream repo. As owner, approve the "first-time contributor" workflow run. The `validate` check must pass and you must approve before merge.

Note: GitHub forks don't copy rulesets either. Team2 owns their fork, so they'd add the same ruleset there (the JSON in `setup-github.sh`), or the org enforces it with an **organization ruleset**.

| Azure DevOps | GitHub |
| --- | --- |
| Branch policy → Build validation (Automatic, Required) | Ruleset → Require status checks (`validate`) |
| Minimum reviewers, requestor can't approve | Ruleset → Require PR + 1 approval |
| Reset votes on push | Dismiss stale approvals on push |
| Fork in another project, same org | Fork in another account or org |
| Explicit Deny on Contribute | Not a collaborator (no write access) |
| Shared YAML template | Reusable workflow (`workflow_call`) |

---

## Security points the exam likes

- **Where does a fork PR's build run?** In the **target** (Project2) project, with Project2's service connections. So a fork PR must never be able to publish or deploy. The template deliberately has no push/deploy step.
- **The YAML comes from the PR.** A PR build uses the pipeline YAML from the PR's merge commit, so Team2 could edit `templates/validation.yml` in their PR. The minimum-reviewer policy is what catches that. For stronger protection, add an **Automatically included reviewers** policy on path `/pipelines/*`, and see the hardened fork variant at the bottom of `fork-validation.yml` (it takes the template from Project2's repo; it needs *Limit job authorization scope* turned off for Team2-Sandbox and Read on the upstream repo for the Team2-Sandbox build service).
- **GitHub repos in Azure Pipelines** have fork settings under *Triggers → Pull request validation*: **Build pull requests from forks**, **Make secrets available to builds of forks** (keep off), **Make fork builds have the same permissions as regular builds**, **Require a team member's comment before building**.
- **GitHub Actions:** `pull_request` runs fork code with a read-only token and no secrets. `pull_request_target` runs with the base repo's secrets: never check out and run fork code under it.

## Clean up

```bash
terraform destroy                                           # Phase 8A
UPSTREAM_PROJECT=Project2-cli TEAM2_PROJECT=Team2-Sandbox-cli ./scripts/cleanup-azdo.sh   # Phase 8B
./scripts/cleanup-azdo.sh                                   # the hand-built Project2 / Team2-Sandbox
gh repo delete <you>/inventory-api --yes                    # Phase 9
```

Delete the fork's project before the upstream one (the cleanup script does this). Revoke the PAT afterwards.

## Check yourself

1. Team2 must contribute but has no write access to the repo. Which code flow? *Forking workflow with PRs.*
2. Which setting makes the PR build run without anyone clicking Queue? *Build validation trigger: Automatic.*
3. Are branch policies copied when you fork? *No. You must apply them to the fork, ideally as code from one shared definition.*
4. How do you make sure the fork runs the *same* checks as Project2? *Both pipelines extend one YAML template; the policy settings come from one Terraform local.*
5. Can an Azure Repos fork live in a different organization? *No. Same org, any project.*
6. A fork PR needs a secret to run integration tests. Safe design? *Don't expose secrets to fork builds. Run those tests after merge.*
