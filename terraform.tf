terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # cpu_options.nested_virtualization came in 6.33.0. 6.37.0 and 6.53.0 fixed an error on a change
    # of cpu_options and a plan that never settled for Capacity Blocks.
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.53.0, < 7.0.0"
    }
  }
}
