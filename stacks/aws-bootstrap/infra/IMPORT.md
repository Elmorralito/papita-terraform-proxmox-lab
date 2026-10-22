# First-time import of existing Free-plan resources

Run once with `AWS_PROFILE=Proxmox-AWS-Agent` after `terraform init`:

```bash
BUCKET=papita-project-tfstate-946033678981-us-east-2-an

terraform import aws_s3_bucket.state "$BUCKET"
terraform import aws_s3_bucket_versioning.state "$BUCKET"
terraform import aws_s3_bucket_server_side_encryption_configuration.state "$BUCKET"
terraform import aws_s3_bucket_public_access_block.state "$BUCKET"
terraform import aws_s3_bucket_ownership_controls.state "$BUCKET"
terraform import aws_s3_bucket_lifecycle_configuration.state "$BUCKET"
terraform import aws_s3_bucket_policy.state "$BUCKET"
terraform import aws_iam_user.tf_state papita-tf-state
terraform import aws_iam_user_policy.tf_state papita-tf-state:papita-tf-state-bucket
```

Then `terraform plan`. Expect:

- create: `papita-boundary`, `papita-tf-plan`, `papita-tf-apply-aws` (+ their inline policies)
- update: `papita-tf-state` (permissions boundary + tighter prefix policy), bucket policy (extra Deny)
- no destroy of the bucket
