<h1 align="center">Welcome to terraform-vpc 👋</h1>
<p>
  <a href="https://anoduck.mit-license.org" target="_blank">
    <img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-yellow.svg" />
  </a>
</p>

> Example of setting up a AWS VPC with Terraform

A small, security-minded AWS environment built with Terraform: a VPC with
public and private subnets, a Debian 12 EC2 instance, and a private S3
bucket the instance reaches through a VPC gateway endpoint.

## Architecture

```mermaid
flowchart LR
    me([My workstation]) -- "SSH :22 (my IP only)" --> ec2

    subgraph VPC["VPC 10.0.0.0/16"]
        subgraph pub["Public subnet 10.0.1.0/24"]
            ec2["EC2: Debian 12<br/>IAM instance role"]
        end
        subgraph priv["Private subnet 10.0.2.0/24"]
            reserved["(reserved for future private hosts)"]
        end
        rt["Public route table"]
        vpce["S3 gateway endpoint"]
    end

    ec2 --> rt
    rt -- "0.0.0.0/0" --> igw["Internet gateway"] --> internet([Internet: HTTP/HTTPS only])
    rt -- "S3 prefix list" --> vpce --> s3[("S3 bucket<br/>private, versioned, encrypted")]
```

## What it builds

| Resource | Purpose |
|---|---|
| VPC + public/private subnets | Network isolation, room to grow |
| Internet gateway + public route table | Outbound internet for the public subnet |
| Security group | SSH in from one IP; HTTP/HTTPS out only |
| EC2 instance (Debian 12) | Latest official Debian AMI, looked up at plan time |
| S3 bucket | Private storage with versioning and SSE-S3 encryption |
| S3 gateway endpoint | Instance-to-S3 traffic stays on the AWS network |
| IAM role + instance profile | Instance gets scoped S3 access with no stored keys |

## Design choices

- **SSH limited to a single IP.** Port 22 is open only to `var.my_ip`, so the
  instance isn't exposed to internet-wide SSH scanning.
- **Tight egress.** Outbound traffic is limited to ports 80 and 443 (via a
  `dynamic` block driven by `var.egress_ports`) instead of AWS's default
  allow-all. That's enough for package updates and HTTPS APIs, and it narrows
  what a compromised host could do.
- **S3 through a gateway endpoint.** S3 traffic routes through the VPC
  endpoint rather than the internet gateway. Gateway endpoints are free and
  keep the data path private.
- **Least-privilege instance role.** The instance gets credentials from an IAM
  role, not access keys on disk. The policy allows only `ListBucket` on this
  one bucket and `GetObject`/`PutObject` on its objects.
- **Bucket hardening.** The public access block is fully on, versioning allows
  recovery from overwrites and deletes, and default encryption is set
  explicitly in code.
- **No hardcoded AMI.** A `data "aws_ami"` lookup pulls the newest official
  Debian 12 image (owner `136693071363`), so the config doesn't go stale.
- **Free-tier friendly.** One small instance, no NAT gateway, and no KMS key,
  which keeps cost near zero.

## Prerequisites

- Terraform >= 1.6
- AWS CLI configured with a non-root IAM profile (`aws sts get-caller-identity`)
- An SSH key at `~/.ssh/id_ed25519.pub`

## Usage

```sh
git clone https://github.com/anoduck/terraform-vpc.git
cd terraform-vpc

cat > terraform.tfvars <<EOF
my_ip       = "$(curl -s https://checkip.amazonaws.com)/32"
bucket_name = "your-globally-unique-bucket-name"
EOF

terraform init
terraform plan
terraform apply

ssh admin@$(terraform output -raw instance_ip)
```

To check S3 access from the instance (no `aws configure` needed):

```sh
sudo apt update && sudo apt install -y awscli
aws s3 ls s3://your-globally-unique-bucket-name
```

## Teardown

```sh
terraform destroy
```

Empty the bucket first, or `destroy` will fail on a non-empty bucket.

## Possible next steps

- Store Terraform state in S3 with a remote backend
- Add a user-data script to bootstrap Nginx
- Manage the instance's configuration with Ansible
- Add Prometheus node_exporter for monitoring

## Author

👤 **Anoduck**

* Website: http://anoduck.github.io
* Github: [@anoduck](https://github.com/anoduck)

## Show your support

Give a ⭐️ if this project helped you!

## 📝 License

Copyright © 2026 [Anoduck](https://github.com/anoduck).<br />
This project is [MIT](https://anoduck.mit-license.org) licensed.

***
_This README was generated with ❤️ by [readme-md-generator](https://github.com/kefranabg/readme-md-generator)_
