variable "intensity" {
  type = number
}

variable "parent_intensity" {
  type = number
}

variable "workers" {
  type = list(string)
}

variable "window" {
  type = map(number)
}

variable "parent_window" {
  type = number
}

variable "down" {
  type = list(string)
}

variable "exited" {
  type = string

  validation {
    condition     = contains(var.workers, var.exited)
    error_message = "exited must name a worker in the group."
  }
}
