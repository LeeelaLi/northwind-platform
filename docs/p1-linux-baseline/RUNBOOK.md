# 项目一执行手册（P1-02 ~ P1-17）

> 前提：P1-01 已完成（VM `vm-orders-onprem-01`，`192.168.56.10`，Mac 可用密钥 SSH 登录）。
> 文件已按 Issue 分好；你只需要按顺序执行命令、核对"验收点"、保存证据。

## 0. 开工前检查（5 分钟）

在 VM 上确认静态 IP 真的生效（你之前贴的 `ip -br a` 只显示了 NAT 网卡）：

```bash
ip -br a                      # 必须看到 enp0s9 ... 192.168.56.10/24
```
在 Mac 上：
```bash
ping -c2 192.168.56.10 && ssh orders-onprem 'hostnamectl --static'
```
若 enp0s9 没有 IP：`sudo netplan apply`，再检查 `/etc/netplan/*.yaml` 权限是否 0600。

**创建 Ansible 就绪快照**（重建演练用它当"全新系统"）。在 VM 上执行一次：
```bash
echo 'nwadmin ALL=(ALL) NOPASSWD:ALL' | sudo tee /etc/sudoers.d/90-bootstrap
sudo chmod 440 /etc/sudoers.d/90-bootstrap && sudo visudo -cf /etc/sudoers.d/90-bootstrap
```
然后在 VirtualBox 里把 VM 关机拍快照 `ansible-ready`（= 干净 OS + 静态 IP + SSH 密钥 + 免密 sudo，没有任何 Ansible 配置）。

## 1. 文件怎么放进仓库（保持 Issue → 分支 → PR）

解压到仓库之外的暂存目录，每个 Issue 只复制该 Issue 的文件（避免 `git pull` 时与未跟踪文件冲突）：

```bash
mkdir -p ~/p1 && unzip -o ~/Downloads/northwind-platform-p1.zip -d ~/p1     # 得到 ~/p1/northwind-platform/
export STAGE=~/p1/northwind-platform
cd ~/<你的路径>/northwind-platform                                           # 你的仓库
gh issue list --milestone "P1 Linux 基线与迁移评估"                           # 记下每个 P1-xx 对应的 #号
```

每个 Issue 的固定动作（把 xx / 路径 / #N 换成下表的值）：

```bash
git switch main && git pull
git switch -c feat/p1-xx-短名
( cd $STAGE && rsync -aR <路径...> ~/<你的路径>/northwind-platform/ )
git add -A && git commit -m "feat: <说明> (#N)"
git push -u origin HEAD
gh pr create --fill --body "Closes #N"
gh pr merge --squash --delete-branch          # 若分支保护要求审批，改在网页合并
```

| Issue | 分支前缀 | 路径（rsync -aR 的参数） | 提交前缀 |
|---|---|---|---|
| P1-02 | chore/p1-02-skeleton | `.gitignore README.md ansible/ansible.cfg ansible/requirements.yml ansible/inventory ansible/group_vars/all.yml ansible/group_vars/orders/vault.yml.example ansible/site.yml docs/p1-linux-baseline/RUNBOOK.md evidence diagrams containers monitoring terraform` | chore |
| P1-03 | feat/p1-03-orders-app | `app` | feat |
| P1-04 | feat/p1-04-base-users | `ansible/roles/base ansible/roles/users` | feat |
| P1-05 | feat/p1-05-ssh-firewall | `ansible/roles/ssh-hardening ansible/roles/firewall` | feat |
| P1-08 | feat/p1-08-postgres | `ansible/roles/postgres` | feat |
| P1-07 | feat/p1-07-app-role | `ansible/roles/app` | feat |
| P1-06 | feat/p1-06-nginx | `ansible/roles/nginx` | feat |
| P1-09 | feat/p1-09-backup | `ansible/roles/backup scripts/ops/fetch_backup.sh docs/p1-linux-baseline/backup-restore.md` | feat |
| P1-10 | feat/p1-10-healthcheck | `ansible/roles/monitoring-agent scripts/ops/healthcheck.sh` | feat |
| P1-11 | feat/p1-11-baseline | `scripts/baseline` | feat |
| P1-12/13 | docs/p1-12-drills | `docs/p1-linux-baseline/drills` | docs |
| P1-14 | docs/p1-14-perf | `docs/p1-linux-baseline/perf` | docs |
| P1-15 | docs/p1-15-migration | `docs/p1-linux-baseline/migration` | docs |
| P1-16 | feat/p1-16-rebuild | `scripts/ops/rebuild.sh scripts/ops/smoke_test.sh docs/p1-linux-baseline/rebuild-acceptance.md` | feat |

**site.yml 与角色的关系**：`ansible/site.yml` 列出了全部 9 个 role，每行末尾标了对应 Issue。
在 P1-02 提交时先把还不存在的 role 行前面加 `#` 注释掉，每合并一个 role 就取消对应那一行的注释。
**执行顺序与 Issue 编号不同**：app 的启动检查依赖数据库，所以按 `04 → 05 → 08(postgres) → 07(app) → 06(nginx) → 09 → 10 → 11` 做。

## 2. P1-02 Ansible 工程初始化

```bash
cd ansible
ansible-galaxy collection install -r requirements.yml
cp group_vars/orders/vault.yml.example group_vars/orders/vault.yml
# 把 CHANGE_ME_hex_only 改成: openssl rand -hex 16 的输出
ansible-vault encrypt group_vars/orders/vault.yml
echo '你的vault口令' > .vault_pass && chmod 600 .vault_pass          # 已被 .gitignore 忽略
export ANSIBLE_VAULT_PASSWORD_FILE=$PWD/.vault_pass                    # 建议写进 ~/.zshrc
ansible orders -m ping
```
**验收**：`ping` 返回 `pong`；`git status` 里看不到 `vault.yml`、`.vault_pass`。

## 3. P1-03 orders-app（本地先看一眼，可选）

文件已在 `app/`。真正部署由 `app` role 完成，本步 PR 只合并代码。可选本地语法检查：`python3 -m py_compile app/app.py`。

## 4. P1-04 base + users

```bash
cd ansible
ansible-playbook site.yml --tags base,users
ansible-playbook site.yml --tags base,users        # 第二遍：changed 必须为 0（幂等）
```
**验收**
```bash
ssh -i ~/.ssh/northwind_ed25519 nwops@192.168.56.10  'id; sudo -n systemctl status nginx >/dev/null 2>&1; sudo -l'
ssh -i ~/.ssh/northwind_ed25519 nwaudit@192.168.56.10 'id; sudo -n true'     # 最后一条必须失败
```
admin 全权限；ops 只有 sudo -l 列出的服务命令；audit 无 sudo，能读日志（adm、systemd-journal 组）。
**证据**：两遍 `PLAY RECAP` 截图存 `evidence/p1-04/`。

## 5. P1-05 ssh-hardening + firewall + fail2ban

> ⚠ 防锁死：**先开第二个终端保持一个已登录的 SSH 会话**，再运行；VirtualBox 控制台可作为最后退路。

```bash
ansible-playbook site.yml --tags ssh,firewall
```
**验收**
```bash
ssh -o PubkeyAuthentication=no nwadmin@192.168.56.10          # 必须 Permission denied (publickey)
ssh orders-onprem 'sudo ufw status numbered; sudo fail2ban-client status sshd; sudo sshd -T | grep -Ei "passwordauth|permitroot|allowgroups"'
```
fail2ban 演示：在 Mac 上连续 4 次 `ssh -o PreferredAuthentications=password baduser@192.168.56.10`，
然后在 VM 上 `sudo fail2ban-client status sshd` 看到 `Banned IP list: 192.168.56.1`。
解封：`sudo fail2ban-client set sshd unbanip 192.168.56.1`（若 Mac 被封而你没有现成会话，用 VirtualBox 控制台，或等 10 分钟自动解封）。

## 6. P1-08 postgres → P1-07 app → P1-06 nginx

```bash
ansible-playbook site.yml --tags postgres
ssh orders-onprem 'sudo -u postgres psql -d orders -Atc "select count(*) from orders"'    # 20000
ansible-playbook site.yml --tags app
ssh orders-onprem 'curl -s localhost:8000/health'
ansible-playbook site.yml --tags nginx
curl -s http://192.168.56.10/health ; curl -s "http://192.168.56.10/orders?limit=2" ; curl -s http://192.168.56.10/reports/summary
```
**验收**：Mac 经 Nginx 访问 4 个接口都返回 JSON；`ssh orders-onprem 'systemctl is-active nginx orders-app postgresql'` 三个 active；
`ssh orders-onprem 'ss -ltn'` 里 5432 只监听 127.0.0.1。
**记录**：`sudo -u postgres psql -c 'show server_version'`（PG 版本以实际为准，写进评估包）。

## 7. P1-09 备份与恢复演练

```bash
ansible-playbook site.yml --tags backup
ssh orders-onprem 'sudo /usr/local/sbin/orders-backup; sudo tail -3 /var/log/orders-backup.log; sudo ls -lh /var/backups/orders'
scripts/ops/fetch_backup.sh                      # 拉到 ~/northwind-backups/（不在仓库里）
```
然后按 `backup-restore.md` 做**恢复演练并记录耗时**。

## 8. P1-10 健康检查与日志，P1-11 监控 agent 与基线

```bash
ansible-playbook site.yml --tags monitoring
ssh orders-onprem 'sudo /usr/local/sbin/orders-healthcheck; echo exit=$?'
ssh orders-onprem 'sudo logrotate -d /etc/logrotate.d/orders-app; curl -s localhost:9100/metrics | head -3'
curl -s http://192.168.56.10:9100/metrics | grep orders_backup        # Mac 访问（UFW 已放行管理网段）
```
采集基线（约 3 分钟）并取回：
```bash
ssh orders-onprem 'sudo bash -s' < scripts/baseline/collect_baseline.sh | tail -3      # 记下输出目录
scp -r orders-onprem:/tmp/baseline-vm-orders-onprem-01-* evidence/baseline/
cp evidence/baseline/baseline-*/rowcounts.txt evidence/baseline/rowcounts.txt         # 重建验收要用
cat evidence/baseline/baseline-*/summary.md
```
提交前检查 `evidence/` 里没有密码、真实公网 IP（`grep -ri password evidence | head`）。

## 9. P1-12/13 故障演练、P1-14 性能排查

按 `drills/` 与 `perf/` 里的文档做。**每个演练前后用快照保护**（`ansible-ready` 之后再建 `drill-base`：VM 已完成全部配置的状态）。
这些文档里的"参考结论"只是预期，**请用你自己的真实输出替换**——面试官看的是你的证据。

## 10. P1-15 迁移评估包、P1-16 重建验收、P1-17 总结

- `migration/assessment.md`：把基线数字、备份恢复耗时、重建耗时填进去。
- 重建验收：`rebuild-acceptance.md` 里的步骤。至少做一次"回滚到 ansible-ready 快照"的重建，**再做一次真正删除 VM 重装**并记录。
- 总结：在 `northwind-portfolio` 仓库写成果摘要，链接到本仓库的关键文档与证据。

## 11. 常见问题

| 现象 | 处理 |
|---|---|
| `sudo: a password is required` | 没做第 0 节的 bootstrap sudoers；或首次运行加 `-K` |
| `Missing sudo password` | 同上 |
| vault 报 `Decryption failed` | `ANSIBLE_VAULT_PASSWORD_FILE` 未设置或口令不对 |
| `couldn't resolve module/action 'community.general.ufw'` | 执行 `ansible-galaxy collection install -r requirements.yml` |
| 改完 SSH/防火墙后连不上 | VirtualBox 控制台登录；`sudo ufw allow from 192.168.56.0/24 to any port 22 proto tcp` |
| `postgresql_user` 报 psycopg2 缺失 | 先单独跑 `--tags postgres` 的第一个任务装包，或重跑一次 |
| apt 锁/下载失败 | 检查 NAT 网卡能上网：`ping -c2 1.1.1.1` |
