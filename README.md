# Terraform Kubernetes Cluster (EKS)

This project deploys a small FastAPI app to Amazon EKS. Terraform builds the network, the cluster and an image registry. A CI/CD pipeline builds the app's container image and deploys it with Helm.

> **Status (December 2026):** I built this in late 2025 as a learning project and haven't redeployed it since. It needs updates before it runs again; see [Known limitations](#known-limitations).

## What it builds

```mermaid
flowchart LR
    A[FastAPI code] -->|docker build| B[Container image]
    B -->|docker push| C[Amazon ECR]
    C -->|helm upgrade| D[2 pods on EKS]
    U[User] --> F[AWS load balancer]
    F -->|port 80 to 8000| D
```

1. **Container image** (`app/`). The Dockerfile packages the FastAPI app and its dependencies. The app listens on port 8000.
2. **Registry** (`infra/main.tf`). An ECR repository stores the image. Each image is tagged with the first 7 characters of the commit SHA.
3. **Network** (`infra/vpc.tf`). A VPC with 3 public and 3 private subnets across 3 availability zones, plus one NAT gateway. Subnet tags tell AWS where to place load balancers.
4. **Cluster** (`infra/main.tf`). An EKS cluster built with the community `terraform-aws-modules/eks` module. It has a managed node group of 2 `t3.small` instances in the private subnets.
5. **App deployment** (`helm/fastapi-eks-demo/`). A Helm chart with two parts:
   - A Deployment that runs 2 pods.
   - A Service of type LoadBalancer that sends traffic from port 80 to port 8000 on the pods.

## Repository layout

```
app/                      FastAPI app and Dockerfile
helm/fastapi-eks-demo/    Helm chart (Deployment and Service)
infra/                    Terraform: VPC, EKS, ECR, remote state
.github/workflows/
  eks.yml                 Builds the infrastructure, pushes the image, deploys with Helm
  destroy.yml             Uninstalls the Helm releases, then runs terraform destroy
```

## Prerequisites

- The bootstrap from [Terraform-GLOBAL](https://github.com/dtolbertcooke/Terraform-GLOBAL). It provides:
  - the S3 state bucket and DynamoDB lock table
  - the SSM parameters under `/tf/global-backend/`
  - the `github-oidc-role-dev` IAM role
- A GitHub repository variable named `AWS_ACCOUNT_ID`.
- An IAM user to grant cluster admin, passed in as `admin_iam_user`.

## Deploy

Push to `dev` or `main`, or run **Deploy to EKS** manually. The workflow:

1. Signs in to AWS through GitHub OIDC, so no AWS keys are stored in GitHub.
2. Reads the backend settings from SSM, then runs `terraform init` and `terraform apply`.
3. Builds the image, pushes it to ECR and runs `helm upgrade --install`.

## Verify

```bash
aws eks update-kubeconfig --name <cluster_name> --region us-east-1
kubectl get pods              # expect 2 pods with status Running
kubectl get svc               # copy the EXTERNAL-IP of the service
curl http://<EXTERNAL-IP>/    # expect {"message":"For demonstration purposes only."}
```

The load balancer can take a few minutes to get an address.

## Tear down

Run **Destroy Infrastructure Pipeline** manually and enter the region. It uninstalls the Helm releases first so the load balancer gets deleted, then runs `terraform destroy`.

EKS, the NAT gateway and the load balancer bill by the hour, so destroy everything after testing.

## Known limitations

- **The Kubernetes version is too old.** Version 1.30 is past EKS support, so you can't create a new cluster on it. Upgrade the version before redeploying; the node image may also need to change to AL2023.
- **The port fix is unverified.** The Service used to target port 8080 while the app listens on 8000. That was fixed in December 2026 but hasn't been tested on a live cluster.
- **The pods aren't hardened.** There are no readiness or liveness probes, no CPU or memory requests or limits, and the container runs as root.
- **The deploy workflow applies on pull requests.** It runs `terraform apply` on pull requests too, when it should only plan there.
- **The workflows need cleanup.** `destroy.yml` force deletes the state lock before it runs, and `deploy.yml` is empty.
- **Versions and locking are dated.** `infra/` has no Terraform or provider version pins, and state locking uses DynamoDB, which is deprecated.
- **Access is broader than it should be.** Cluster admin goes to an IAM user rather than a role. IRSA is enabled but unused, and the cluster endpoint is public.

## Roadmap

- A supported Kubernetes version
- Probes, resource limits and a non-root container
- EKS Pod Identity
- Ingress through the AWS Load Balancer Controller
- Reusing my own network module from [Terraform-VPC-Infrastructure](https://github.com/dtolbertcooke/Terraform-VPC-Infrastructure)

## Glossary

- **Image:** the packaged app plus everything it needs to run.
- **Pod:** one running copy of the image.
- **Deployment:** keeps the requested number of pods running and replaces any that crash.
- **Service:** a stable address in front of the pods. Type LoadBalancer also creates an AWS load balancer.
- **Node group:** the EC2 instances the pods run on.
- **Helm chart:** a set of templated Kubernetes files, filled in with values at deploy time.

## Author

Doug Tolbert-Cooke
