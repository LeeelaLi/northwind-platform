# 贡献与变更流程

本仓库模拟企业平台团队的工作方式，所有变更都通过 PR 完成。

## 流程
Issue → 分支 → PR → 检查/评审 → 合并 → 发布 → （必要时）回滚

## 分支命名
`feat/xxx`、`fix/xxx`、`docs/xxx`、`ci/xxx`、`chore/xxx`

## 提交规范
`feat:` 新功能　`fix:` 修复　`docs:` 文档　`ci:` 流水线　`chore:` 杂项
示例：`docs: add rbac matrix draft`

## 规则
1. 不直接向 main 提交
2. 每个 PR 关联一个 Issue（`Closes #12`）
3. 不提交密钥、订阅 ID、tfstate、tfvars
4. 基础设施变更必须附 plan 结果和回滚方案
