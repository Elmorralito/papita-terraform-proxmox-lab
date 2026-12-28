terraform {
  required_version = ">= 1.11.0"

  required_providers {
    truenas = {
      source = "truenas/truenas"
      # 1.7+ looks up dataset identity with pool.dataset.query extra.properties=["guid"].
      # On TrueNAS 25.04 that lookup returns ENOENT even when get_instance succeeds.
      # 1.6.2 imports and reads datasets by name only. NAS is 25.10; revisit the pin
      # only after a live import plan succeeds on a newer provider.
      version = "1.12.0"
    }
  }
}
