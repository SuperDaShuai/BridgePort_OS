-- 060 更新 permission_level 列注释：补充 5=跟单、6=单证员，明确权限等级语义
-- 仅修改列注释，不改类型与默认值，非破坏性
ALTER TABLE operators
  MODIFY COLUMN permission_level TINYINT NOT NULL DEFAULT 3
  COMMENT '权限等级 1=超级管理员 2=业务主管 3=业务员 4=财务 5=跟单 6=单证员'
  AFTER email;
