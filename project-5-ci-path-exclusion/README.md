# AZ-400 Lab: Project 5, CI trigger that ignores `/folder1`

> **Scenario (from the Contoso case study):** Project5 will contain a Git repository in Azure Repos
> and a continuous integration trigger that will initiate a build in response to any change
> **except** for changes within `/folder1` of the repository.

**Exam answer in one line:** use a **CI trigger with a path filter that excludes `/folder1`**
(YAML `trigger.paths.exclude`, or *Triggers > Continuous integration > Path filters > Exclude /folder1*
in the classic editor). Not a branch policy, not a scheduled trigger, not a gated check-in.

---

## What's in the lab

```
.
├── azure-pipelines.yml          # CI trigger: branches main + feature/*, paths.exclude folder1
├── .github/workflows/ci.yml     # GitHub Actions equivalent (paths-ignore: folder1/**)
├── app/                         # tiny Flask API + pytest + Dockerfile (what CI builds)
├── docs/                        # NOT excluded: proves "docs-only" changes still build
├── folder1/                     # EXCLUDED: changes here alone must not build
├── infra/terraform/main.tf      # optional: project, repo, pipeline and PR policy as code
└── scripts/
    ├── setup-azdo.sh            # az CLI: project, repo, push, pipeline, PR build policy
    ├── setup-github.sh          # gh CLI: private repo + push
    ├── test-trigger.sh          # pushes 5 test commits and grades which ones built
    └── would-trigger.py         # offline simulator of the Azure path filter
```

## Prerequisites

| Need | For |
|---|---|
| Azure DevOps organization (free tier is fine) and a PAT with Code R/W, Build R/Execute, Project R/W, Policy R/W | Azure part |
| `az` CLI + `az extension add --name azure-devops` | setup-azdo.sh |
| A Microsoft-hosted parallel job (request the free grant at https://aka.ms/azpipelines-parallelism-request if new org) or a self-hosted agent | running builds |
| `gh` CLI signed in | GitHub part |
| Python 3.10+, git | local simulator |

## Part 1: Understand it offline (5 minutes)

```bash
git init -b main && git add -A && git commit -m "init"
echo change >> folder1/notes.txt && git commit -am "folder1 only" && ./scripts/would-trigger.py HEAD
#   excluded  folder1/notes.txt
#   => NO BUILD (every changed file is excluded)
echo change >> app/app.py && git commit -am "app change" && ./scripts/would-trigger.py HEAD
#   => BUILD TRIGGERED
./scripts/would-trigger.py --files folder1/a.txt docs/b.md     # mixed change => BUILD TRIGGERED
./scripts/would-trigger.py --files folder10/x.txt Folder1/x.txt # neither is excluded (prefix is per folder, case sensitive)
```

## Part 2: Azure DevOps (the exam scenario)

```bash
export ORG_URL=https://dev.azure.com/<your-org>
export AZURE_DEVOPS_EXT_PAT=<your-pat>
./scripts/setup-azdo.sh       # creates Project5, project5-repo, project5-ci, PR policy
./scripts/test-trigger.sh azdo
```

Expected result:

```
TEST                         EXPECTED ACTUAL   RESULT
1 folder1 only               SKIP     SKIP     PASS
2 app code                   RUN      RUN      PASS
3 docs (not excluded)        RUN      RUN      PASS
4 folder1 + app together     RUN      RUN      PASS
5 app with [skip ci]         SKIP     SKIP     PASS
```

Then check it in the portal: **Pipelines > project5-ci > Runs**. Each run's first step prints the files
in the commit, so you can see that no run ever contains only `folder1/` changes.

**Do it by hand in the classic editor too** (the exam often shows this screen):
Pipelines > project5-ci > Edit > ⋮ > **Triggers** > Continuous integration >
tick *Override the YAML continuous integration trigger from here* > Path filters > **Exclude** `/folder1`.
Save, push a folder1-only change, and confirm nothing runs. Untick it afterwards so the YAML is the source of truth again.

**PR validation:** open a PR from a feature branch to `main` that only touches `folder1/`.
The *Project5 PR validation* policy is not required (its path filter `/*;!/folder1/*` doesn't match), so the PR can complete without a build.
Touch `app/` in the PR and the build becomes required.

### Optional: Terraform instead of the script

```bash
cd infra/terraform
export AZDO_ORG_SERVICE_URL=$ORG_URL AZDO_PERSONAL_ACCESS_TOKEN=$AZURE_DEVOPS_EXT_PAT
terraform init
terraform apply -target=azuredevops_git_repository.repo    # creates project + empty repo
git remote add azdo-tf "$(terraform output -raw repo_url)" # push the lab to it (see setup-azdo.sh for the auth header)
terraform apply                                            # pipeline + PR policy
```

## Part 3: GitHub Actions equivalent

```bash
./scripts/setup-github.sh
./scripts/test-trigger.sh github
```

Same five expected results. GitHub uses `paths-ignore: ['folder1/**']` on `push` and `pull_request`.

## Exam notes (the bits that get tested)

| Concept | Azure Pipelines | GitHub Actions |
|---|---|---|
| Exclude a folder | `trigger.paths.exclude: [folder1]` | `paths-ignore: ['folder1/**']` |
| Path syntax | relative to repo root; a folder name covers everything below it; wildcards allowed; **case sensitive** | glob patterns; `folder1` alone would match only a *file* named folder1 |
| Mixed change (excluded + other files) | **builds** (skipped only if *every* changed file is excluded) | builds |
| Include and exclude together | allowed (`include` then `exclude` narrows it) | not on the same event: use `paths` with `!folder1/**` instead |
| Skip one commit | `[skip ci]`, `***NO_CI***`, `[skip azurepipelines]` in the head commit message | `[skip ci]`, `[skip actions]`, etc. |
| PR builds | Azure Repos ignores YAML `pr:`; use a **branch policy > Build validation** with its own path filter (`/*;!/folder1/*`) | `pull_request` + `paths-ignore` |
| Classic pipelines | Triggers tab > Path filters > Exclude `/folder1` | n/a |
| Batch pushes | `batch: true` queues one run for all pushes made while a run is in progress | concurrency groups |

**Why the other answer choices are wrong for Project5**
- *Branch policy:* governs PRs into a branch, not CI on every push.
- *Scheduled trigger:* builds on a timer, not "in response to any change".
- *Gated check-in:* TFVC only, and Project5 is Git.
- *Pipeline completion trigger:* starts after another pipeline, not on a code change.

**Gotchas worth remembering**
1. A GitHub required status check from a workflow that was skipped by `paths-ignore` stays *pending* and blocks merge. Azure branch policies with a path filter handle this cleanly (the policy simply doesn't apply).
2. Path filters are evaluated on the files changed in the *push*, not per commit. That's why `test-trigger.sh` pushes each commit on its own, and creates the test branch with an empty push first.

## Clean up

```bash
az devops project delete --id "$(az devops project show --project Project5 --query id -o tsv)" --yes
gh repo delete project5-path-exclusion --yes        # needs: gh auth refresh -s delete_repo
```
