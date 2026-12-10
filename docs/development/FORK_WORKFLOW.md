# 个人 fork 的分支与 PR 流程

本规则适用于 [TianchunGu/lorvex](https://github.com/TianchunGu/lorvex)。
个人功能先在 fork 内合并、使用和验证；使用满意并得到仓库所有者明确指示后，
再向 [boyugou/lorvex](https://github.com/boyugou/lorvex) 提交新的上游 PR。
不要因 GitHub 将上游识别为默认目标而误投 PR。

## 分支职责

| 分支 | 用途 | 更新规则 |
| --- | --- | --- |
| `main` | 个人日常使用的稳定版本 | 仅通过 fork 内部 PR 合入（个人功能／修复用 Squash，上游同步用 Merge commit） |
| `upstream-sync` | 上游 `main` 的镜像 | 只快进至 `upstream/main`，不加入个人提交 |
| `codex/<功能名>` | 一项个人功能或修复 | 从最新个人 `main` 创建，向 fork 的 `main` 提 PR，以 Squash and merge 合入 |
| `codex/sync-upstream-<日期>` | 集成一次上游更新 | 从个人 `main` 创建，合并镜像分支并解决冲突，再提内部 PR 并以 Merge commit 合入 |
| `site`、`gh-pages` | 独立网站源码和发布结果 | 保持独立，不合入应用分支 |

远程 `origin` 指向 `TianchunGu/lorvex`，`upstream` 指向 `boyugou/lorvex`。
`main` 继续作为默认分支，日常工作区停留在 `main`，功能开发使用独立工作区。
不要重新引入一个长期存在的个人集成分支来代替 `main`。

## 个人修改

1. 拉取 `origin`，让本地 `main` 快进至 `origin/main`。
2. 从最新个人 `main` 创建 `codex/<功能名>` 分支及独立工作区。
3. 完成修改、自审及适用检查。Swift 修改执行
   `apps/apple/script/verify_swift.sh`，核心修改另加 `--core`；推送前执行
   `apps/apple/script/verify_static_gates.sh`。提交只包含本任务内容，使用中文语义提交
   和 GitHub noreply 提交身份，遵循仓库的公开安全要求。
4. 将功能分支推送到 `origin`，显式指定目标仓库与基分支创建 Draft PR：

   ```sh
   gh pr create --repo TianchunGu/lorvex --base main --head codex/<功能名> --draft
   ```

   命令中的 `<功能名>` 是占位符，运行前替换为真实名称。PR 附相关 Issue、
   验证结果及必要的界面截图，验证通过后转为可合并。
5. 使用 **Squash and merge**（`gh pr merge --squash`）合并，随后更新本地 `main`。
   仓库已开启自动删除已合并分支，远程功能分支会在合并后自动清理；确认 `main` 已包含
   压缩提交后，可删除对应的本地已完成分支（使用 `git branch -D`）；仍被其他 PR 或
   工作区引用的分支继续保留。

`main` 强制要求 PR，审批人数为 0，管理员同样遵循规则，禁止强推和删除。
仓库启用 Squash and merge（默认用于个人 PR，默认提交标题取 PR 标题）和 Merge commit
（仅保留给上游同步 PR，以维持与 `upstream-sync` 的共同祖先），禁用 Rebase 合并，
开启合并后自动删除头分支，不要求线性历史。`main` 上已有的历史合并提交保持原状，不做重写。
Apple CI 当前仅手动触发，因此不把它绑定为必需状态检查；本地验证证据仍需提供。

## 同步上游

先检查工作区干净，并核对远程地址。以下命令在日常工作区执行，镜像分支不得在其他
工作区被检出；若 Git 拒绝切换，应先检查工作区占用，不能强制覆盖。

```sh
git fetch upstream
git fetch origin
git switch upstream-sync
git merge --ff-only origin/upstream-sync
git merge-base --is-ancestor upstream-sync upstream/main
git merge --ff-only upstream/main
git push origin upstream-sync
git switch main
git merge --ff-only origin/main
git switch -c codex/sync-upstream-YYYYMMDD
git merge --no-ff upstream-sync
```

将 `YYYYMMDD` 替换为日期；同日再次集成时使用不同后缀。各命令依次执行，任何一步
失败即停止，不继续运行后续命令。祖先检查也会拦住上游回退到较早提交的情况，
不能只依赖 merge 的“已经是最新”提示。如果祖先检查或快进失败，检查是否发生上游历史改写或镜像
误入个人提交，保留现状并报告，不 reset 或强推。

在同步集成分支解决冲突、审查上游变化、运行适用验证，再向
`TianchunGu/lorvex:main` 提 PR，**必须使用 Merge commit 合并**（不要对上游同步 PR
使用 Squash，否则 Git 会丢失与 `upstream-sync` 的共同祖先，导致后续同步重复冲突）。
冲突修复和个人适配都留在集成分支，不能写回 `upstream-sync`。合并后更新本地 `main`，
镜像分支仍与上游一致。

## 已有分支的保留依据

2026-12-10 整理时：

- `codex/personal` 曾通过 [fork PR #1](https://github.com/TianchunGu/lorvex/pull/1)
  集成输入法修复；通过 [fork PR #2](https://github.com/TianchunGu/lorvex/pull/2)
  合入 `main` 后，停止其第二主分支用途，与已完成的
  `codex/personal-ime-composition` 一起清理。
- `codex/fix-ime-composition` 被
  [上游 PR #16](https://github.com/boyugou/lorvex/pull/16) 和现有工作区使用，保留。
  在该 PR 关闭或合并并确认工作区不再使用前，不删除或重写。
- `codex/lorvex-182-runtime-check` 相对整理前的 `main` 尚有 5 个未合入提交，
  同时落后 163 个提交；保留待独立审查，不自动合入或删除。
- `codex/lorvex-sequoia-ios18` 相对整理前的 `main` 没有独有提交，落后 159 个提交；
  本次仍保留，不扩大清理范围。这些数量是整理时的历史快照。

## 后续向上游贡献

向上游贡献是独立决定，不随 fork 内部合并自动发生。获得明确指示后，
从最新 `upstream-sync` 创建只包含目标功能的贡献分支，排除 fork 专属流程文档和
其他个人修改，验证后再向 `boyugou/lorvex:main` 创建 Draft PR。
现有上游 PR #16 继续保留原有关系。
