# AZ-400 hands-on labs

Seven step-by-step labs based on the Contoso case study for the AZ-400 exam (Azure DevOps Engineer Expert). They use Azure Pipelines, GitHub Actions, Terraform, Bicep, Docker and Kubernetes.

| # | Lab | What it covers |
|---|---|---|
| 1 | [Incremental builds and third-party SDKs](project-1-incremental-sdk/) | Self-hosted agents, Managed DevOps Pools, custom images |
| 2 | [Fork workflow with a build policy](project2-fork-build-policy/) | Forks, pull requests, branch policies |
| 3 | [SonarQube integration](project3-sonarqube/) | Code analysis and quality gates |
| 4 | [Docker image to Azure Container Registry](project-4-docker-acr/) | Image build and push, optional AKS deployment |
| 5 | [CI trigger that ignores a folder](project-5-ci-path-exclusion/) | Path filters on CI triggers |
| 6 | [Deploy only when active bugs = 0](project6-bug-gate-lab/) | Work item query gates |
| 7 | [Deployment group kept in desired state](project-7-deployment-group-dsc/) | Deployment pools, Automation DSC, Machine Configuration |

Start with the README in each lab's folder.

## Workflows do not run from this repository

GitHub only runs workflows found in `.github/workflows` at the top of a repository. The ones here sit inside each lab's folder, so pushing to this repository starts nothing. To run one, follow that lab's guide and push the lab folder to its own repository.

## Keep secrets out

Never commit tokens, passwords, `.env` files or `terraform.tfvars`. The labs read them from environment variables or pipeline secrets.
