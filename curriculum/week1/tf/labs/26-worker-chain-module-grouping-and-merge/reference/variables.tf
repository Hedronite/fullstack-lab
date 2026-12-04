variable "workers" {
  description = "Workers in start order. Each one depends on the workers listed before it."
  type = list(object({
    name = string
    zone = string
    tags = optional(map(string), {})
  }))
}
