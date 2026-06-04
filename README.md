# ibmacs-container

本仓库用于把 IBM ACS、IBM TSS、IBM TPM simulator 和 MariaDB 组织成一个本地可启动的 Docker Compose 集群。

## 仓库结构

```text
.
├── Dockerfile                  # 多阶段镜像构建：ACS server 和 TPM simulator
├── docker-compose.yml          # 本地集群编排，包含 db、tpm-sim、acs-server 三个容器
├── patches/                    # 构建时应用到 IBM TSS / IBM ACS 源码的补丁
├── scripts/
│   ├── acs-server-entrypoint.sh        # ACS server 容器启动脚本
│   └── bootstrap-local-secrets.sh      # 从旧部署目录整理本地 secrets 的辅助脚本
├── secrets.example/            # secrets 目录示例和说明
├── secrets/                    # 本地运行证书和密钥目录，不应提交到仓库
└── docs/                       # 迁移说明和补充文档
```

## 准备证书和密钥

启动前需要在本地 `secrets/` 目录放入自己的证书和密钥。至少需要：

- `secrets/pcakey.pem`：ACS Privacy CA 私钥。
- `secrets/pcacert.pem`：ACS Privacy CA 证书，需要和 `pcakey.pem` 匹配。
- `secrets/imakey.der`：传给 ACS server `-imacert` 参数的 IMA 证书。
- `secrets/rootcerts.txt`：可信 EK 根证书列表。

`rootcerts.txt` 中的路径需要写容器内路径，例如：

```text
/run/acs-secrets/swtpm-localca-rootca-cert.pem
/run/acs-secrets/issuercert.pem
```

并且这些证书文件本身也要放到 `secrets/` 目录下。Compose 会把本地 `./secrets` 只读挂载到 ACS server 容器的 `/run/acs-secrets`。

如果你从旧的本地 ACS 部署迁移，可以使用辅助脚本生成运行时目录：

```bash
./scripts/bootstrap-local-secrets.sh /root/acs-ubuntu ./secrets
```

执行后请检查 `secrets/rootcerts.txt`，确认里面引用的是 `/run/acs-secrets/<filename>`。

注意：`secrets/` 已经在 `.gitignore` 和 `.dockerignore` 中排除，本地私钥不会被提交，也不会被打进镜像。

## 编译镜像

可以直接通过 Compose 编译两个本地镜像：

```bash
docker compose build
```

也可以单独编译某个目标：

```bash
docker compose build acs-server
docker compose build tpm-sim
```

默认基础镜像和数据库镜像可以通过 `.env` 覆盖。可以先复制示例配置：

```bash
cp .env.example .env
```

常用变量：

```text
ACS_PORT=2323
ACS_SQL_PASSWORD=123456
ACS_SQL_DATABASE=tpm2
UBUNTU_IMAGE=ubuntu:22.04
MARIADB_IMAGE=mariadb:10.11
```

## 镜像编译原理

`Dockerfile` 使用多阶段构建：

1. `tpm-sim-builder` 阶段下载 IBM TPM simulator 源码包 `ibmtpm1682.tar.gz`，编译 `tpm_server`。
2. `acs-builder` 阶段下载 IBM TSS `ibmtss1.6.0.tar.gz`，应用 `patches/ibmtss-1.6.0-ima.patch`，然后编译并安装 TSS。
3. `acs-builder` 继续下载 IBM ACS `ibmacs1658.tar.gz`，应用 `patches/ibmacs1658-custom.patch`，然后编译 ACS server、client、clientenroll 和相关动态库。
4. `acs-server` 运行阶段只拷贝编译产物、运行时依赖和启动脚本。
5. `tpm-sim` 运行阶段只拷贝 TPM simulator 的 `tpm_server`。

也就是说，镜像构建时会临时下载上游源码，应用本仓库维护的 patch，再进行编译；运行镜像中只保留运行所需文件。

## 启动集群

启动全部服务：

```bash
docker compose up -d
```

查看状态：

```bash
docker compose ps
```

查看 ACS server 日志：

```bash
docker compose logs -f acs-server
```

停止集群：

```bash
docker compose down
```

如果需要同时删除数据库和 TPM simulator 的持久化卷：

```bash
docker compose down -v
```

## 访问集群

ACS server 默认监听 `2323` 端口，Compose 会把容器端口 `2323` 映射到宿主机的 `${ACS_PORT:-2323}`。

从宿主机访问：

```bash
nc -vz 127.0.0.1 2323
```

从同一个 Compose 网络内访问：

```text
acs-server:2323
```

容器内也包含编译出的 ACS 工具，可以进入 `acs-server` 容器排查：

```bash
docker compose exec acs-server bash
```

数据库由 `db` 容器提供，默认数据库名是 `tpm2`，默认 root 密码是 `123456`，都可以通过 `.env` 修改。

## 三个容器之间的关系

- `db`：MariaDB 数据库容器，保存 ACS server 运行时需要的数据库表和数据。`acs-server` 启动时会等待数据库可用，并在缺少表结构时导入 `/opt/acs/dbinit.sql`。
- `tpm-sim`：IBM TPM simulator 容器，提供 TPM command port `2321` 和 platform port `2322`。TPM 状态保存在 `tpm-state` volume 中。
- `acs-server`：ACS 服务容器，连接 `db:3306` 使用数据库，连接 `tpm-sim:2321/2322` 使用模拟 TPM，并读取 `/run/acs-secrets` 下的本地证书和密钥。宿主机通过 `ACS_PORT` 访问它。

启动顺序由 `docker-compose.yml` 管理：`acs-server` 依赖 `db` 健康检查通过，并等待 `tpm-sim` 可连接后再启动服务。
