-- 059 orders 表新增 internal_remark（内部备注）字段，多行文本，不进 PI 模板，仅列表展示
ALTER TABLE orders ADD COLUMN internal_remark TEXT NULL COMMENT '内部备注（多行，不在 PI 模板展示）' AFTER shipping_mark;
