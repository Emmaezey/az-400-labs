variable "upstream_project_name" {
  description = "The project that owns the code and the build policy (Project2 in the exam table)."
  type        = string
  default     = "Project2"
}

variable "team2_project_name" {
  description = "Team2's own project, where their fork lives."
  type        = string
  default     = "Team2-Sandbox"
}

variable "team2_members" {
  description = "Email addresses of Team2 developers. Each gets a Basic license (first 5 users in an org are free)."
  type        = list(string)
  default     = []
}

variable "required_reviewers" {
  description = "Minimum approvals on a PR into main, on top of the build policy."
  type        = number
  default     = 1
}
