terraform {
  required_version = ">= 1.11.0"

  required_providers {
    truenas = {
      source = "truenas/truenas"
      # 1.7+ looks up dataset identity with pool.dataset.query extra.properties=["guid"].
      # On TrueNAS 25.04 that lookup returns ENOENT even when get_instance succeeds.
      # 1.6.2 imports and reads datasets by name only. Revisit after the NAS is 25.10+.
      version = "1.6.2"
    }
  }
}
