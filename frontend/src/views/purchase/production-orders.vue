<template>
  <el-card shadow="never" class="page-card">
    <!-- 页面标题 + 来源筛选 -->
    <div class="page-header" style="display: flex; align-items: center; gap: 16px;">
      <h2 class="page-title">采购管理 - 采购订货单 (POD)</h2>
      <el-radio-group v-model="filterType" size="small">
        <el-radio-button value="order">外销订单</el-radio-button>
        <el-radio-button value="sample">样品单</el-radio-button>
      </el-radio-group>
    </div>

    <!-- 列表（树形：多供应商订单可展开子任务单；不再显示采购订货单编号列；默认不展开） -->
    <el-table v-loading="loading" :data="filteredList" stripe
      row-key="rowKey" :tree-props="{ children: 'children' }">
      <el-table-column label="采购合同编号" width="190">
        <template #default="{ row }">
          <strong style="color: #2563eb;">{{ (row.is_sub && row.sub_order) ? (row.sub_order.po_number || row.sub_order.sub_contract_no) : poNumber(row) }}</strong>
        </template>
      </el-table-column>
      <el-table-column label="客户名称" min-width="180" show-overflow-tooltip>
        <template #default="{ row }">
          {{ clientNameWithCountry(row) }}
        </template>
      </el-table-column>
      <el-table-column label="供应商" min-width="200" show-overflow-tooltip>
        <template #default="{ row }">
          <template v-if="!(row.is_parent && row.children?.length > 0)">
            <strong>{{ supplierName(row) || '—' }}</strong>
          </template>
        </template>
      </el-table-column>
      <el-table-column label="排产数量 / 品类" width="170" align="right">
        <template #default="{ row }">
          <template v-if="!(row.is_parent && row.children?.length > 0)">
            <strong>{{ row.total_qty || 0 }}</strong> PCS
            <span class="sub-text">/ {{ row.product_kind_count || 0 }} 品类</span>
          </template>
        </template>
      </el-table-column>
      <el-table-column label="交货期" width="130">
        <template #default="{ row }">
          <template v-if="!(row.is_parent && row.children?.length > 0)">
            {{ deliveryDate(row) || '尽快' }}
          </template>
        </template>
      </el-table-column>
      <el-table-column label="订货单预览与导出" width="190" align="center">
        <template #default="{ row }">
          <el-button v-if="!(row.is_parent && row.children?.length > 0)" type="warning" size="small" @click="openPreview(row)">📋 预览采购订货单</el-button>
        </template>
      </el-table-column>
      <el-table-column label="操作" width="100" align="center" fixed="right">
        <template #default="{ row }">
          <el-button v-if="canMaintain && !(row.is_parent && row.children?.length > 0)" link type="primary" @click="openEdit(row)">编辑</el-button>
        </template>
      </el-table-column>
      <template #empty>暂无订单数据，请先在外销订单中创建订单</template>
    </el-table>

    <!-- ========== 预览弹窗 ========== -->
    <el-dialog
      v-model="previewVisible" :close-on-click-modal="false"
      :title="`采购订货单 - ${currentOrder?.ref_number || currentOrder?.pi_number || ''}`"
      width="1100px"
      destroy-on-close
      top="3vh"
      class="doc-dialog"
    >
      <div class="doc-toolbar no-print">
        <el-button v-if="canMaintain" type="success" :icon="Download" :loading="downloading" @click="onExportExcel">下载 Excel (.xlsx 模板版)</el-button>
        <el-button type="warning" :icon="Printer" @click="onPrint">打印 / 另存为 PDF</el-button>
      </div>

      <div class="doc-page" v-html="previewHtml"></div>

      <template #footer>
        <el-button @click="previewVisible = false">关 闭</el-button>
      </template>
    </el-dialog>

    <!-- ========== 编辑弹窗（4 分区：基础参数 / 核心电气配置 / 其他要求 / 明细行扩展） ========== -->
    <el-dialog
      v-model="editVisible" :close-on-click-modal="false"
      title="编辑采购订货单"
      width="1080px"
      destroy-on-close
      top="3vh"
    >
      <el-form ref="editFormRef" :model="editForm" label-position="top">
        <!-- 子任务单选择器（多供应商订单才显示，可切换编辑不同供应商的子任务单） -->
        <el-form-item v-if="editForm.sub_orders && editForm.sub_orders.length > 0" label="当前编辑的子任务单">
          <el-select v-model="editForm.active_sub_index" placeholder="选择子任务单" style="width: 100%">
            <el-option v-for="(so, i) in editForm.sub_orders" :key="i"
              :label="`${so.po_number || so.sub_contract_no} - ${so.supplier_name || '未指定供应商'}`" :value="i" />
          </el-select>
        </el-form-item>

        <!-- 分区 1：基础参数（不再包含供应商字段；子任务单模式显示关联合同号） -->
        <el-divider content-position="left">一、基础参数（可关联订单自动填充）</el-divider>
        <el-row :gutter="16">
          <el-col :span="12">
            <el-form-item label="采购合同编号 *" required>
              <el-input v-model="editForm.po_number" :disabled="editForm.is_sub" />
            </el-form-item>
          </el-col>
          <el-col :span="12">
            <el-form-item label="交货日期 *" required>
              <el-input v-model="editForm.delivery_date" clearable placeholder="选日期，或输入文字如：收到定金后30天">
                <template #append>
                  <el-popover v-model:visible="deliveryPickerVisible" placement="bottom-end" :width="330" trigger="click">
                    <template #reference>
                      <el-button :icon="Calendar" title="选择日期" />
                    </template>
                    <el-date-picker
                      v-model="deliveryPickerValue"
                      type="date"
                      inline
                      value-format="YYYY-MM-DD"
                      @change="onDeliveryDatePick"
                    />
                  </el-popover>
                </template>
              </el-input>
            </el-form-item>
          </el-col>
        </el-row>
        <el-row :gutter="16">
          <el-col :span="12">
            <el-form-item label="发货地址">
              <el-select v-model="editForm.shipping_address" clearable placeholder="请选择发货地址" style="width: 100%">
                <el-option value="永康总部" label="永康总部" />
                <el-option value="武义工厂" label="武义工厂" />
              </el-select>
            </el-form-item>
          </el-col>
        </el-row>

        <!-- 分区 1（续）：产品明细扩展字段（支持添加/删除明细行，保存后同步至预览打印与 Excel 下载） -->
        <div class="ext-toolbar">
          <el-button type="primary" size="small" @click="addItemRow">+ 添加明细行</el-button>
          <span class="ext-hint">可添加自定义行或删除不需要的行，保存后预览/打印与 Excel 下载同步生效</span>
        </div>
        <el-table :data="editingItems" border size="small" style="width: 100%">
          <el-table-column label="序号" width="50" align="center" type="index" />
          <el-table-column label="产品型号" width="150">
            <template #default="{ row }">
              <el-input v-if="row._custom" v-model="row.model" size="small" placeholder="输入自定义型号" />
              <template v-else>
                <strong>{{ row.supplier_model || row.model || '—' }}</strong>
                <div v-if="row.supplier_model && row.model" style="font-size:10px; color:#94a3b8; margin-top:2px;">自编号: {{ row.model }}</div>
              </template>
            </template>
          </el-table-column>
          <el-table-column label="图片" width="70" align="center">
            <template #default="{ row }">
              <el-image
                v-if="row.img_url"
                :src="row.img_url"
                fit="cover"
                :preview-src-list="[row.img_url]"
                preview-teleported
                hide-on-click-modal
                style="width:40px; height:40px; border-radius:4px; display:block; margin:0 auto;"
              />
              <span v-else style="color:#cbd5e1;">—</span>
            </template>
          </el-table-column>
          <el-table-column label="数量" width="80" align="right">
            <template #default="{ row }">
              <el-input-number v-if="row._custom" v-model="row.qty" size="small" :min="0" :controls="false" style="width: 100%" />
              <template v-else>{{ row.qty }}</template>
            </template>
          </el-table-column>
          <el-table-column label="详细规范" min-width="280">
            <template #default="{ row }">
              <el-input
                v-model="row.detail_spec"
                type="textarea"
                :rows="4"
                size="small"
                :placeholder="'根据产品类型自动生成配置模板'"
                @focus="ensureDetailSpecTemplate(row)"
              />
              <el-button
                v-if="!row._custom"
                link
                type="primary"
                size="small"
                style="margin-top: 2px;"
                @click="fillDetailSpecTemplate(row)"
              >重新生成模板</el-button>
            </template>
          </el-table-column>
          <el-table-column label="备注" min-width="120">
            <template #default="{ row }">
              <el-input v-model="row.remark" size="small" />
            </template>
          </el-table-column>
          <el-table-column label="删" width="50" align="center">
            <template #default="{ $index }">
              <el-button link type="danger" @click="editingItems.splice($index, 1)">✕</el-button>
            </template>
          </el-table-column>
        </el-table>

        <!-- 分区 2：核心电气配置（多行文本模板，类似详细规范） -->
        <el-divider content-position="left">二、核心电气、传感器与部件配置</el-divider>
        <el-row :gutter="16">
          <el-col :span="24">
            <el-form-item label="产品类型">
              <el-select
                v-model="editForm.product_config_types"
                multiple
                filterable
                allow-create
                default-first-option
                clearable
                placeholder="选择产品类型（可多选），选中后下方自动出现配置字段"
                style="width: 100%"
              >
                <el-option
                  v-for="t in productConfigTypes"
                  :key="t.id"
                  :label="t.product_type"
                  :value="t.product_type"
                />
              </el-select>
            </el-form-item>
          </el-col>
        </el-row>

        <!-- 模块二多行文本：选择类型自动追加对应区块，多个类型间用【标题】+空行分隔 -->
        <el-row :gutter="16">
          <el-col :span="24">
            <el-form-item label="配置内容">
              <el-input
                v-model="editForm.product_config_text"
                type="textarea"
                :rows="10"
                placeholder="选择产品类型后自动追加对应字段模板，可在此基础上编辑"
              />
              <el-button
                link
                type="primary"
                size="small"
                style="margin-top: 2px;"
                @click="regenConfigTemplate"
              >重新生成模板</el-button>
            </el-form-item>
          </el-col>
        </el-row>

        <!-- 配件关联选择：插头分类单选 -->
        <el-divider content-position="left">插头配件关联</el-divider>
        <el-row :gutter="16">
          <el-col :span="24">
            <el-form-item label="选择插头型号">
              <el-select
                v-model="editForm.plug_accessory_id"
                filterable
                clearable
                placeholder="从插头分类中选一个型号"
                style="width: 100%"
              >
                <el-option
                  v-for="a in filteredAccessories"
                  :key="a.id"
                  :label="`${a.name}${a.specs ? ' / ' + a.specs : ''}`"
                  :value="a.id"
                >
                  <div style="display:flex; align-items:center; gap:10px; width:100%;">
                    <img
                      v-if="a.image_url"
                      :src="a.image_url"
                      style="width:36px; height:36px; object-fit:contain; border:1px solid #ebeef5; border-radius:4px; background:#fff;"
                      alt=""
                    />
                    <div
                      v-else
                      style="width:36px; height:36px; border:1px dashed #dcdfe6; border-radius:4px; background:#fafafa; display:flex; align-items:center; justify-content:center; color:#c0c4cc; font-size:11px;"
                    >无图</div>
                    <div style="flex:1; min-width:0;">
                      <div style="font-size:14px; color:#303133; overflow:hidden; text-overflow:ellipsis; white-space:nowrap;">{{ a.name }}</div>
                      <div v-if="a.specs" style="font-size:12px; color:#909399; overflow:hidden; text-overflow:ellipsis; white-space:nowrap;">{{ a.specs }}</div>
                    </div>
                  </div>
                </el-option>
              </el-select>
              <!-- 已选插头大图预览（改选项时同步更新） -->
              <div
                v-if="editForm.plug_accessory_id && selectedPlugAccessory?.image_url"
                style="margin-top:10px;"
              >
                <div style="font-size:12px; color:#909399; margin-bottom:6px;">已选插头预览</div>
                <img
                  :src="selectedPlugAccessory.image_url"
                  :alt="selectedPlugAccessory.name"
                  style="max-width:160px; max-height:120px; object-fit:contain; border:1px solid #ebeef5; border-radius:6px; background:#fff; cursor:zoom-in;"
                  @click="previewPlugImg(selectedPlugAccessory.image_url)"
                />
              </div>
            </el-form-item>
          </el-col>
        </el-row>

        <!-- 包装说明（模块二之后、其他要求之前） -->
        <el-divider content-position="left">包装说明</el-divider>
        <el-row :gutter="16">
          <el-col :span="24">
            <el-form-item label="包装说明">
              <el-input v-model="editForm.packaging_note" type="textarea" :rows="5" placeholder="无" />
            </el-form-item>
          </el-col>
        </el-row>

        <!-- 分区 3：其他要求 -->
        <!-- 分区 3：其他要求（合并原模块3+4，只保留图片上传 + 多行备注） -->
        <el-divider content-position="left">三、其他要求（图片 + 备注）</el-divider>
        <el-row :gutter="16">
          <el-col :span="24">
            <el-form-item label="实物图片（可多张，下载采购订货单 Excel 时自动插入「包装与运输说明」下方，靠左独占一行）">
              <div class="plug-photos-wrap">
                <div v-for="(p, i) in editForm.plug_photos" :key="i" class="plug-photo-thumb">
                  <img :src="p" />
                  <el-button class="plug-photo-del" link type="danger" :icon="Close" @click="editForm.plug_photos.splice(i, 1)" />
                </div>
                <el-upload
                  v-if="editForm.plug_photos.length < 8"
                  :show-file-list="false"
                  :before-upload="onPlugPhotoSelect"
                  accept="image/*"
                  multiple
                >
                  <div class="plug-photo-add">＋ 上传照片</div>
                </el-upload>
              </div>
            </el-form-item>
          </el-col>
          <el-col :span="24">
            <el-form-item label="备注">
              <el-input v-model="editForm.remark_note" type="textarea" :rows="5" placeholder="无" />
            </el-form-item>
          </el-col>
        </el-row>
      </el-form>

      <template #footer>
        <el-button @click="editVisible = false">取消</el-button>
        <el-button type="warning" :loading="saving" @click="onSave">保存</el-button>
      </template>
    </el-dialog>
  </el-card>
</template>

<script setup>
import { onMounted, reactive, ref, computed, watch } from 'vue'
import { ElMessage } from 'element-plus'
import { Printer, Download, Close, Calendar } from '@element-plus/icons-vue'
import { listOrders, getOrder, updateOrder } from '@/api/orders'
import { listSamples, getSample, updateSample } from '@/api/samples'
import { listSuppliers } from '@/api/suppliers'
import { listProducts, listProductConfigs } from '@/api/products'
import { listCategories as listAccessoryCategories, listAccessories } from '@/api/accessories'
import { getCompanySettings } from '@/api/companySettings'
import { formatMoney, getOrderTotals, printDocument } from '@/utils/docUtils'
import { useUserStore } from '@/stores/user'

const userStore = useUserStore()
// 任务单维护权限：跟单(5)/主管(2)/管理员(1)可编辑，业务员(3)只读（仅查看自己的任务单，不可编辑、不可下载 Excel）
const canMaintain = userStore.permissionLevel <= 5 && userStore.permissionLevel !== 3
const downloading = ref(false)

// 4 个下拉选项常量（来自上传的 Excel 模板数据验证）
const VOLTAGE_OPTIONS = [
  '交流 220伏 (50赫兹)',
  '交流 220伏 (60赫兹)',
  '交流 110伏 (60赫兹)',
  '宽电压 交流 100-240伏',
  '直流 6伏 (适配器供电)',
  '直流 5伏 (Type-C充电)',
  '交流 127伏 (60赫兹)'
]
const CHARGE_MODE_OPTIONS = [
  '内置变压器 + 宽电压设计',
  '外置专用电源适配器充电',
  'Type-C 智能快充方案',
  '干电池供电 (5号/7号)'
]
const BATTERY_OPTIONS = [
  '4伏 / 4.0安时 蓄电池',
  '6伏 / 4.0安时 蓄电池',
  '3.7伏 锂电池系统',
  '7.4伏 动力锂电池组',
  '8000mA锂电池',
  '不配电池 (客户自配)'
]
const PTC_OPTIONS = [
  '是 (必须带PTC保护板)',
  '否 (不带PTC保护)'
]

// 默认文本（从模板示例值带出，用户可改）
const POWER_CORD_DEFAULT = '无'
const PACKING_DEFAULT = '无'
const LOGO_REQ_DEFAULT = '无'

// 子任务单独立字段：优先从 src（子任务单）读取，回退到 fb（顶层 po）
// 保证两个子合同编辑内容各自独立，互不影响
// 模块3+4合并后只保留 plug_photos 和 remark_note 两个独立字段
function readSubFields(src, fb = {}) {
  const s = src || {}
  const f = fb || {}
  const types = Array.isArray(s.product_config_types) && s.product_config_types.length
    ? [...s.product_config_types]
    : (Array.isArray(f.product_config_types) ? [...f.product_config_types] : [])
  let configData = (s.product_config_data && typeof s.product_config_data === 'object')
    ? { ...s.product_config_data }
    : (f.product_config_data && typeof f.product_config_data === 'object' ? { ...f.product_config_data } : null)
  // 旧字段兼容：无 config_data 时从旧字段构建
  if (!configData) {
    configData = {
      board_model: s.board_model || f.board_model || '',
      work_voltage: s.work_voltage || f.work_voltage || '',
      charge_mode: s.charge_mode || f.charge_mode || '',
      battery_spec: s.battery_spec || f.battery_spec || '',
      ptc_protection: s.ptc_protection || f.ptc_protection || ''
    }
  }
  // 从 config_data 还原文本（带【类型】标题分组，多个类型间空行分隔；已保存过文本优先用原文本）
  let configText = s.product_config_text || f.product_config_text || ''
  if (!configText && types.length) {
    const typeMap = new Map((productConfigTypes.value || []).map(t => [t.product_type, t]))
    const blocks = []
    for (const typeName of types) {
      const cfg = typeMap.get(typeName)
      const fields = cfg && Array.isArray(cfg.config_fields) ? cfg.config_fields : []
      const lines = [`【${typeName}】`]
      for (const f of fields) {
        const v = configData[f.key]
        if (v !== undefined && v !== null && v !== '') {
          lines.push(`${f.label}:${v}`)
        } else {
          lines.push(`${f.label}:`)
        }
      }
      blocks.push(lines.join('\n'))
    }
    configText = blocks.join('\n\n')
  }
  return {
    product_config_types: types,
    product_config_data: configData,
    product_config_text: configText,
    plug_photos: Array.isArray(s.plug_photos) ? [...s.plug_photos] : (Array.isArray(f.plug_photos) ? [...f.plug_photos] : []),
    remark_note: s.remark_note ?? f.remark_note ?? '',
    packaging_note: s.packaging_note ?? f.packaging_note ?? '',
    shipping_address: s.shipping_address ?? f.shipping_address ?? '',
    // accessories_ids[] 存 JSON 数组，前端 UI 用单选，取第一个
    plug_accessory_id: (Array.isArray(s.accessories_ids) && s.accessories_ids.length) ? s.accessories_ids[0]
      : (Array.isArray(f.accessories_ids) && f.accessories_ids.length ? f.accessories_ids[0] : null)
  }
}

const loading = ref(false)
const saving = ref(false)
const list = ref([])
// 来源筛选：order=仅外销订单 / sample=仅样品单
const filterType = ref('order')
const filteredList = computed(() => list.value.filter((row) => row.ref_type === filterType.value))
const supplierOptions = ref([])
const companySettings = ref({})

// ===== 配件选择 =====
const accessoryCategoryList = ref([])  // 所有配件分类（其他地方可能用到）
const accessoryList = ref([])          // 所有配件
const pendingAccessoryId = ref(null)   // 下拉框中暂存的配件 id
// 生产任务单只需要插头分类下的配件
const PLUG_CATEGORY_NAME = '插头'
const filteredAccessories = computed(() => {
  return accessoryList.value.filter(a => {
    const cat = accessoryCategoryList.value.find(c => c.id === a.category_id)
    return cat && cat.name === PLUG_CATEGORY_NAME
  })
})
// 已选插头的完整配件对象（用于下方大图预览）
const selectedPlugAccessory = computed(() => {
  const id = editForm.value.plug_accessory_id
  if (!id) return null
  return accessoryList.value.find(a => a.id === id) || null
})
// 点开大图预览（新标签打开 base64）
function previewPlugImg(url) {
  if (!url) return
  const w = window.open('', '_blank')
  if (w) {
    w.document.write(`<img src="${url}" style="max-width:100%; max-height:100vh; object-fit:contain;">`)
    w.document.close()
  }
}

// 加载配件分类 + 配件列表
async function loadAccessories() {
  try {
    const cats = await listAccessoryCategories()
    accessoryCategoryList.value = cats || []
    const accs = await listAccessories({ pageSize: 500 })
    accessoryList.value = accs.list || accs || []
  } catch {
    accessoryCategoryList.value = []
    accessoryList.value = []
  }
}

// 配件分类 id → name 映射
const accCategoryNameMap = computed(() => {
  const m = new Map()
  for (const c of accessoryCategoryList.value) m.set(c.id, c.name)
  return m
})
const accNameMap = computed(() => {
  const m = new Map()
  for (const a of accessoryList.value) m.set(a.id, a)
  return m
})

// 添加配件（防止重复）
function appendSelectedAccessory(accId) {
  if (!accId) return
  const ids = editForm.value.accessories_ids || []
  if (ids.includes(accId)) {
    ElMessage.warning('该配件已添加')
    return
  }
  ids.push(accId)
  editForm.value.accessories_ids = ids
  // 同步追加成纯文本到 product_config_text（模块二内容末尾）
  const acc = accNameMap.value.get(accId)
  if (acc) {
    const catName = accCategoryNameMap.value.get(acc.category_id) || '配件'
    const line = `【配件·${catName}】${acc.name}${acc.specs ? ' / ' + acc.specs : ''}`
    const cur = editForm.value.product_config_text || ''
    editForm.value.product_config_text = cur ? cur + '\n' + line : line
  }
}

// 从已添加列表移除配件
function removeAccessory(accId) {
  const ids = (editForm.value.accessories_ids || []).filter(id => id !== accId)
  editForm.value.accessories_ids = ids
  // 同步从 product_config_text 中删除对应行
  const acc = accNameMap.value.get(accId)
  if (acc) {
    const catName = accCategoryNameMap.value.get(acc.category_id) || '配件'
    const line = `【配件·${catName}】${acc.name}${acc.specs ? ' / ' + acc.specs : ''}`
    let cur = editForm.value.product_config_text || ''
    const escaped = line.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
    cur = cur.replace(new RegExp('^' + escaped + '\\s*\\n?', 'gm'), '')
    editForm.value.product_config_text = cur.trim()
  }
}

// UI 按钮：添加后清空 pendingAccessoryId
function appendPendingAccessory() {
  if (!pendingAccessoryId.value) {
    ElMessage.warning('请先选择一个配件')
    return
  }
  appendSelectedAccessory(pendingAccessoryId.value)
  pendingAccessoryId.value = null
}

// 预览
const previewVisible = ref(false)
const previewHtml = ref('')
const currentOrder = ref(null)

// 编辑
const editVisible = ref(false)
const editFormRef = ref()
const editForm = ref({})
const editingOrderId = ref(null)
const editingRefType = ref('order')
const editingItems = ref([])
// 详情明细缓存（用于子任务单切换时按 product_ids 重新过滤）
const detailItemsCache = ref([])
// 详情快照缓存 + 产品库映射缓存（用于子任务单切换时重新过滤）
const detailExtsCache = ref([])
// 记录 editingItems 当前是为哪个子订单构建的（区分"用户切换下拉框"和"openEdit 重新打开弹窗"）
const editingSubIndex = ref(null)
const productMapCache = ref({})
// 原始 production_order JSON 缓存（保存时合并结构字段 is_parent/sub_orders/po_no，避免覆盖丢失）
const originalPoCache = ref({})

// 分页拉取全量产品库建映射（后端 parsePagination 上限 200/页，必须循环翻页）
async function fetchAllProductsMap() {
  const map = {}
  const pageSize = 200
  try {
    const first = await listProducts({ page: 1, pageSize })
    const list = first.list || []
    const total = Number(first.total) || list.length
    list.forEach(p => { map[p.id] = p })
    const totalPages = Math.ceil(total / pageSize)
    for (let pg = 2; pg <= totalPages; pg++) {
      const next = await listProducts({ page: pg, pageSize })
      ;(next.list || []).forEach(p => { map[p.id] = p })
    }
  } catch { /* 映射失败时回退明细自带值 */ }
  return map
}

// 以产品库为准解析产品：先按 product_id 查，查不到按型号（our_model/model）兜底匹配
function resolveProd(row, productMap) {
  if (row.product_id && productMap[row.product_id]) return productMap[row.product_id]
  const m = row.supplier_model || row.model || ''
  if (!m) return null
  return Object.values(productMap).find(p => (p.our_model && p.our_model === m) || p.model === m) || null
}

// 装箱量格式化：4 → "4件/箱"，空值 → "—"
function formatPcsPerCtn(v) {
  if (v === null || v === undefined || v === '' || v === 0) return '—'
  return `${v}件/箱`
}

// 产品配置管理：所有产品类型定义（来自 product_configs 表）
const productConfigTypes = ref([])

// 监听产品类型变化（幂等增量更新，保留用户已填内容）：
// 新增类型 → 文本中无对应【标题】区块时追加；移除类型 → 删除对应区块
watch(() => editForm.value.product_config_types, (newTypes, oldTypes) => {
  const nt = [...(newTypes || [])]
  const ot = [...(oldTypes || [])]
  if (!nt.length) {
    // 无选中时清空文本
    editForm.value.product_config_text = ''
    return
  }
  const added = nt.filter(t => !ot.includes(t))
  const removed = ot.filter(t => !nt.includes(t))
  let text = (editForm.value.product_config_text || '').trim()
  if (removed.length) text = removeConfigBlocks(text, removed)
  if (added.length) {
    // 幂等保护：openEdit/子任务单切换程序化回填时文本已含对应区块，不重复追加
    const missing = added.filter(t => !text.includes(`【${t}】`))
    if (missing.length) {
      const blocks = buildConfigTemplateText(missing)
      if (blocks) text = text ? text + '\n\n' + blocks : blocks
    }
  }
  editForm.value.product_config_text = text
}, { deep: true })

// 生成带【类型】标题的配置模板（每个类型一个区块，区块间空行分隔，多类型时分隔清晰）
function buildConfigTemplateText(selectedTypes) {
  const typeMap = new Map(productConfigTypes.value.map(t => [t.product_type, t]))
  const blocks = []
  for (const typeName of selectedTypes) {
    const cfg = typeMap.get(typeName)
    const fields = cfg && Array.isArray(cfg.config_fields) ? cfg.config_fields : []
    const lines = [`【${typeName}】`]
    for (const f of fields) lines.push(`${f.label}:`)
    blocks.push(lines.join('\n'))
  }
  return blocks.join('\n\n')
}

// 从文本中移除指定类型的区块（按【标题】行解析分组，无标题的行保留）
function removeConfigBlocks(text, removedTypes) {
  if (!text) return ''
  const removedSet = new Set(removedTypes)
  const blocks = []
  let current = null
  for (const line of text.split('\n')) {
    const m = line.match(/^【(.+?)】\s*$/)
    if (m) {
      if (current) blocks.push(current)
      current = { title: m[1], lines: [line] }
    } else if (current) {
      current.lines.push(line)
    } else {
      current = { title: null, lines: [line] }
    }
  }
  if (current) blocks.push(current)
  return blocks
    .filter(b => !b.title || !removedSet.has(b.title))
    .map(b => b.lines.join('\n'))
    .join('\n\n')
    .trim()
}

// 重新生成模板：按当前所选产品类型完整重建（覆盖已填内容）
function regenConfigTemplate() {
  const types = editForm.value.product_config_types || []
  if (!types.length) {
    ElMessage.warning('请先选择产品类型')
    return
  }
  editForm.value.product_config_text = buildConfigTemplateText(types)
}

// 从文本解析回 product_config_data（保存时）
function parseConfigTextToData(text, allTypes, selectedTypes) {
  const typeMap = new Map(allTypes.map(t => [t.product_type, t]))
  const data = {}
  const lines = (text || '').split('\n').map(s => s.trim()).filter(Boolean)
  const allFields = []
  for (const typeName of selectedTypes) {
    const cfg = typeMap.get(typeName)
    if (cfg && Array.isArray(cfg.config_fields)) {
      allFields.push(...cfg.config_fields)
    }
  }
  for (const line of lines) {
    if (/^【.+?】$/.test(line)) continue // 跳过【类型】标题行
    // 匹配 "标签:值" 或 "标签：值"
    const m = line.match(/^(.+?)[:：](.*)$/)
    if (m) {
      const label = m[1].trim()
      const value = m[2].trim()
      const field = allFields.find(f => f.label === label)
      if (field) {
        data[field.key] = value
      }
    }
  }
  return data
}

/* ========== 工具：JSON 字段兼容解析（对象/字符串/null） ========== */
function parseDoc(val) {
  if (!val) return {}
  if (typeof val === 'string') {
    try { return JSON.parse(val) || {} } catch { return {} }
  }
  return val
}

/* ========== 交货日期：任务单自己的字段（production_order.delivery_date） ========== */
// 支持日期与文字（如"收到定金后30天"）；DATE 字段返回的 ISO 串只取日期部分
function normalizeDateText(v) {
  const s = String(v || '')
  return /^\d{4}-\d{2}-\d{2}T/.test(s) ? s.slice(0, 10) : s
}
// 任务单交货日期：子任务单优先取自己的，其次顶层 po，最后回退源单（兼容老数据）
function deliveryDate(row) {
  const po = parseDoc(row.production_order)
  const poDate = row.is_sub ? (row.sub_order?.delivery_date || po.delivery_date) : po.delivery_date
  return normalizeDateText(poDate) || normalizeDateText(row.delivery_date) || ''
}
const deliveryPickerVisible = ref(false)
const deliveryPickerValue = ref('')
function onDeliveryDatePick(val) {
  if (!val) return
  editForm.value.delivery_date = val
  deliveryPickerVisible.value = false
}

/* ========== 列表派生字段 ========== */
function poNumber(row) {
  const po = parseDoc(row.production_order)
  const refNo = row.ref_number || row.pi_number || row.sample_number || ''
  return po.po_number || po.po_no || (refNo ? refNo + 'PO' : '—')
}
function supplierName(row) {
  if (row.supplier_name) return row.supplier_name
  // 单供应商样品单：回退到生产任务单 JSON 中的 supplier_name
  const po = parseDoc(row.production_order)
  if (po.supplier_name) return po.supplier_name
  if (row.is_sub && row.sub_order?.supplier_name) return row.sub_order.supplier_name
  const sid = row.supplier_id || po.supplier_id
  if (sid) {
    const s = supplierOptions.value.find(x => x.id === sid)
    if (s) return s.name
  }
  return ''
}

// 客户名称 + 所在国家（订单行 client_country，样品单行 country）
function clientNameWithCountry(row) {
  const name = row.client_short_name || row.client_name || ''
  if (!name) return '—'
  const country = row.client_country || row.country || ''
  return country ? `${name}（${country}）` : name
}

/* ========== 数据加载（合并外销订单 + 样品单） ========== */
async function loadList() {
  loading.value = true
  try {
    // 1. 外销订单：客户自行报关 + 我司代办报关（都生成生产任务单）
    const d = await listOrders({ page: 1, pageSize: 500 })
    const orderList = (d.list || [])
      .filter((o) => o.customs_responsibility !== '请选择')
      .map((o) => ({ ...o, ref_type: 'order', ref_number: o.pi_number }))
    // 2. 样品单：全部（默认按客户自行报关逻辑生成生产任务单）
    const ds = await listSamples({ page: 1, pageSize: 500 })
    const sampleList = (ds.list || []).map((s) => ({ ...s, ref_type: 'sample', ref_number: s.sample_number }))
    // 3. 合并：按创建时间倒序
    const merged = [...orderList, ...sampleList].sort((a, b) => {
      const ta = new Date(a.created_at || a.signing_date || 0).getTime()
      const tb = new Date(b.created_at || b.signing_date || 0).getTime()
      return tb - ta
    })
    // 4. 构造树形：多供应商订单生成子任务单虚拟行
    // 对有子任务单的订单，批量拉取明细以计算各子任务单的排产数量和品类数
    const parentRows = merged.filter((row) => {
      const po = parseDoc(row.production_order)
      return Array.isArray(po.sub_orders) && po.sub_orders.length > 0
    })
    const itemsMap = new Map()
    if (parentRows.length) {
      const detailPromises = parentRows.map(async (row) => {
        const api = row.ref_type === 'sample' ? getSample : getOrder
        const detail = await api(row.id)
        return { key: `${row.ref_type}-${row.id || row.ref_number}`, items: detail.items || [] }
      })
      const details = await Promise.all(detailPromises)
      for (const { key, items } of details) itemsMap.set(key, items)
    }

    list.value = merged.map((row) => {
      const po = parseDoc(row.production_order)
      const rowKey = `${row.ref_type}-${row.id || row.ref_number}`
      const subs = Array.isArray(po.sub_orders) ? po.sub_orders : []
      if (subs.length > 0) {
        // 隐藏未指定供应商的子任务单（supplier_id 为空/null）
        const activeSubs = subs.filter(so => so.supplier_id)
        // 从明细计算各子任务单的排产数量和品类数
        const allItems = itemsMap.get(rowKey) || []
        if (activeSubs.length === 0) {
          // 全未指定：退化为单行显示
          return {
            ...row,
            rowKey,
            supplier_id: row.supplier_id || po.supplier_id || null,
            supplier_name: row.supplier_name || po.supplier_name || '',
            product_kind_count: row.item_count || 0
          }
        }
        return {
          ...row,
          rowKey,
          is_parent: true,
          children: activeSubs.map((so, i) => {
            const pids = Array.isArray(so.product_ids) ? so.product_ids : []
            const pidSet = new Set(pids.map(id => Number(id)))
            const subItems = allItems.filter(it => pidSet.has(Number(it.product_id)))
            const subQty = subItems.reduce((sum, it) => sum + (Number(it.qty) || 0), 0)
            const subKinds = new Set(subItems.map(it => it.product_id)).size
            return {
              ...row,
              rowKey: `${rowKey}-sub-${i}`,
              is_sub: true,
              sub_order: so,
              supplier_id: so.supplier_id,
              supplier_name: so.supplier_name,
              sub_index: subs.indexOf(so), // 保留原始索引（与 JSON 中位置对应）
              total_qty: subQty,
              product_kind_count: subKinds
            }
          })
        }
      }
      // 单供应商：从生产任务单 JSON 补充供应商信息（样品单表 JOIN 无供应商时回退）
      return {
        ...row,
        rowKey,
        supplier_id: row.supplier_id || po.supplier_id || null,
        supplier_name: row.supplier_name || po.supplier_name || '',
        product_kind_count: row.item_count || 0
      }
    })
  } catch { /* 拦截器 */ }
  finally { loading.value = false }
}

async function loadOptions() {
  try {
    const [s, co] = await Promise.all([
      listSuppliers({ page: 1, pageSize: 500 }),
      getCompanySettings()
    ])
    supplierOptions.value = s.list
    companySettings.value = co || {}
  } catch { /* 拦截器 */ }
}

// 电源线/插头实物照片：压缩至 800px 长边 JPEG base64（最多 8 张，随 production_order JSON 保存）
function onPlugPhotoSelect(file) {
  if (!Array.isArray(editForm.value.plug_photos)) editForm.value.plug_photos = []
  if (editForm.value.plug_photos.length >= 8) {
    ElMessage.warning('最多上传 8 张照片')
    return false
  }
  const MAX_SIDE = 800
  const reader = new FileReader()
  reader.onload = (evt) => {
    const img = new Image()
    img.onload = () => {
      const scale = Math.min(1, MAX_SIDE / Math.max(img.width, img.height))
      const canvas = document.createElement('canvas')
      canvas.width = Math.round(img.width * scale)
      canvas.height = Math.round(img.height * scale)
      const ctx = canvas.getContext('2d')
      ctx.fillStyle = '#ffffff' // 透明底转 JPEG 时垫白，避免发黑
      ctx.fillRect(0, 0, canvas.width, canvas.height)
      ctx.drawImage(img, 0, 0, canvas.width, canvas.height)
      editForm.value.plug_photos.push(canvas.toDataURL('image/jpeg', 0.82))
    }
    img.src = evt.target.result
  }
  reader.readAsDataURL(file)
  return false // 阻止 el-upload 自动上传
}

/* ========== 预览：生成采购订货单 HTML（复刻上传的 Excel 模板） ========== */
async function openPreview(row) {
  try {
    const detail = row.ref_type === 'sample'
      ? await getSample(row.id)
      : await getOrder(row.id)
    currentOrder.value = { ...detail, ref_number: row.ref_number, ref_type: row.ref_type }
    // 分页拉全产品库建映射，取供应商型号（与编辑弹窗一致，映射失败时回退自编号）
    const productMap = await fetchAllProductsMap()
    // 加载产品配置类型（用于预览模块二动态渲染）
    try {
      const pcd = await listProductConfigs({ page: 1, pageSize: 100 })
      window.__PRODUCT_CONFIG_TYPES__ = pcd.list || []
    } catch { window.__PRODUCT_CONFIG_TYPES__ = [] }
    const company = companySettings.value || {}
    const supplier = supplierOptions.value.find(s => s.id === detail.supplier_id) || {}
    // 子任务单行：传入 sub_order 用于过滤明细和替换供应商
    const subOrder = row.is_sub ? row.sub_order : null
    const po = parseDoc(currentOrder.value.production_order)
    const hasNullSupplierGroup = (po.sub_orders || []).some(s => !s.supplier_id)
    currentOrder.value = { ...currentOrder.value, sub_order: subOrder, sub_index: row.sub_index }
    previewHtml.value = buildPurchaseOrderHtml(currentOrder.value, company, supplier, productMap, subOrder, row.is_sub ? row.sub_index : null, hasNullSupplierGroup)
    previewVisible.value = true
  } catch { /* 拦截器 */ }
}

function buildPurchaseOrderHtml(order, company, supplier, productMap = {}, subOrder = null, subIndex = null, hasNullSupplierGroup = false) {
  const po = parseDoc(order.production_order)
  const exts = po.item_extensions || []
  const hasSnapshot = exts.length > 0 && exts[0] && exts[0].model !== undefined
  // 统一的行过滤：普通行按 product_ids 快照匹配，自定义行按 _sub_index 归属匹配
  const subFilter = (pid, rowSubIdx, itemSupplierId) => {
    if (!subOrder) {
      return pid ? true : (rowSubIdx === null || rowSubIdx === undefined)
    }
    const pids = Array.isArray(subOrder.product_ids) ? subOrder.product_ids.filter(Boolean) : []
    // 当前子订单是"未指定供应商"组 → 收所有自定义行（其他子订单已被挡掉）
    const isNullSupplierGroup = subOrder.supplier_id === null || subOrder.supplier_id === undefined
    if (!pid) {
      if (isNullSupplierGroup) return true
      // 自定义行：hasNullSupplierGroup=true 时只能保留明确属于本子订单的（避免污染）；
      // 否则宽松保留所有（兼容历史数据，没有专门归属）
      if (hasNullSupplierGroup) return rowSubIdx === subIndex
      return rowSubIdx === subIndex || rowSubIdx === undefined || rowSubIdx === null
    }
    if (pids.length > 0) {
      return new Set(pids.map(id => Number(id))).has(Number(pid))
    }
    if (subOrder.supplier_id !== null && subOrder.supplier_id !== undefined) {
      const itemSid = itemSupplierId !== undefined
        ? Number(itemSupplierId)
        : (productMap[pid] ? Number(productMap[pid].supplier_id) : null)
      return itemSid !== null && itemSid === Number(subOrder.supplier_id)
    }
    return false
  }
  // 子任务单内部顺序：以 subOrder.product_ids 为准（与编辑弹窗顺序一致），自定义行排在其后
  const orderByPids = (rows, pidOf) => {
    if (!subOrder) return rows
    const pids = (Array.isArray(subOrder.product_ids) ? subOrder.product_ids : []).map(Number)
    const rank = new Map(pids.map((p, i) => [p, i]))
    const regular = rows.filter(r => pidOf(r))
    const customs = rows.filter(r => !pidOf(r))
    regular.sort((a, b) => {
      const ra = rank.has(Number(pidOf(a))) ? rank.get(Number(pidOf(a))) : 9999
      const rb = rank.has(Number(pidOf(b))) ? rank.get(Number(pidOf(b))) : 9999
      return ra - rb
    })
    return [...regular, ...customs]
  }
  const today = new Date()
  const orderDate = today.toISOString().slice(0, 10)
  // 扩展映射：按 product_id 做 key（回退路径用）
  const extMap = new Map()
  for (const e of exts) {
    const pid = Number(e.product_id)
    if (!Number.isNaN(pid)) extMap.set(pid, e)
  }
  // 原始 items 列表（仅作为回退，hasSnapshot=true 时不会用）
  const allItems = order.items || []
  // 行源：优先用 item_extensions 快照（带用户编辑），否则回退原始 items（同样要按子订单过滤）
  const rows = hasSnapshot
    ? orderByPids(
        exts.filter(e => subFilter(e.product_id, e._sub_index ?? null, e.product_supplier_id)),
        (e) => e.product_id
      ).map((e) => {
        const prod = resolveProd(e, productMap)
        return {
          model: (prod && prod.our_model) || e.supplier_model || e.model || '',
          supplier_model: e.supplier_model || (prod ? (prod.our_model || '') : ''),
          qty: Number(e.qty) || 0,
          img_url: e.img_url || (prod ? (prod.img_url || '') : ''),
          pcs_per_ctn: prod ? (prod.pcs_per_ctn ?? '') : (e.pcs_per_ctn || ''),
          detail_spec: e.detail_spec || '',
          remark: e.remark || ''
        }
      })
    : orderByPids(
        allItems.filter(it => subFilter(it.product_id, null, it.product_supplier_id)),
        (it) => it.product_id
      ).map((it) => {
        const prod = resolveProd(it, productMap)
        const ext = extMap.get(Number(it.product_id)) || {}
        return {
          model: (prod && prod.our_model) || it.model || '',
          supplier_model: prod ? (prod.our_model || '') : (it.supplier_model || ''),
          qty: it.qty || 0,
          img_url: it.img_url || (prod ? (prod.img_url || '') : ''),
          pcs_per_ctn: prod ? (prod.pcs_per_ctn ?? '') : (it.pcs_per_ctn || ''),
          detail_spec: ext.detail_spec || '',
          remark: ext.remark || ''
        }
      })
  const totalQty = rows.reduce((s, r) => s + (Number(r.qty) || 0), 0)

  // 通用样式（与新 Excel 模板配色一致）
  const BORDER = '1px solid #1F4E78'
  const HEAD_BG = 'background:#1F4E78; color:#fff;'
  const SECTION_BG = 'background:#D9E1F2;'
  const cellStyle = `border:${BORDER}; padding:6px 8px; font-size:11px; vertical-align:middle;`
  const headStyle = `border:${BORDER}; padding:6px 8px; font-size:11px; font-weight:bold; text-align:center; ${HEAD_BG}`
  const sectionStyle = `border:${BORDER}; padding:6px 10px; font-size:11px; font-weight:bold; ${SECTION_BG}`

  // ===== 一、产品明细清单（7 列结构：序号/型号/图片/数量/详细规范(F:G)/备注） =====
  const detailRows = rows.map((r, idx) => {
    const detailSpecHtml = (r.detail_spec || '').split('\n').map(line =>
      `<div style="margin:0; line-height:1.5;">${(line || '').replace(/</g, '&lt;')}</div>`
    ).join('') || '—'
    return `<tr>
      <td style="${cellStyle} text-align:center;">${idx + 1}</td>
      <td style="${cellStyle}"><strong>${r.model}</strong></td>
      <td style="${cellStyle} text-align:center;">${r.img_url ? `<img src="${r.img_url}" style="width:36px; height:36px; object-fit:cover; border-radius:3px; display:block; margin:0 auto;" />` : '—'}</td>
      <td style="${cellStyle} text-align:right;">${r.qty || 0}</td>
      <td style="${cellStyle}" colspan="2">${detailSpecHtml}</td>
      <td style="${cellStyle}">${(r.remark || '').replace(/</g, '&lt;')}</td>
    </tr>`
  }).join('')

  // ===== 子任务单字段：优先从 subOrder 读取（保证两个子合同内容各自独立） =====
  const sf = readSubFields(subOrder, po)
  const photos = Array.isArray(sf.plug_photos) ? sf.plug_photos : []
  const remarkText = sf.remark_note || ''
  const packagingText = sf.packaging_note || ''

  // ===== 统一采购备注：模块2 电气配置文本（直接显示多行文本内容）=====
  const configData = (sf.product_config_data && typeof sf.product_config_data === 'object') ? sf.product_config_data : null
  const configTypes = Array.isArray(sf.product_config_types) ? sf.product_config_types : []
  // 优先用 product_config_text（多行文本），其次用旧格式从 configData 生成
  let generalRemarksText = ''
  const configText = sf.product_config_text || ''
  if (configText.trim()) {
    generalRemarksText = configText.split('\n').map(line =>
      `<div style="margin:0; line-height:1.6;">${(line || '').replace(/</g, '&lt;')}</div>`
    ).join('')
  } else if (configData) {
    // 旧格式回退：从 configData 逐字段生成
    const allCfgTypes = (window.__PRODUCT_CONFIG_TYPES__ || productConfigTypes.value || [])
    const remarksLines = []
    const seenKeys = new Set()
    for (const typeName of configTypes) {
      const cfg = allCfgTypes.find(t => t.product_type === typeName)
      if (cfg && Array.isArray(cfg.config_fields)) {
        for (const f of cfg.config_fields) {
          if (seenKeys.has(f.key)) continue
          seenKeys.add(f.key)
          const v = configData[f.key]
          if (v !== undefined && v !== null && v !== '') {
            remarksLines.push(`${f.label}：${v}`)
          }
        }
      }
    }
    if (remarksLines.length) {
      generalRemarksText = remarksLines.map(l =>
        `<div style="margin:0; line-height:1.6;">${l.replace(/</g, '&lt;')}</div>`
      ).join('')
    }
  }
  // 旧字段兼容（无 configData 时）
  if (!generalRemarksText && !configData) {
    const legacy = [
      { label: '主板型号', key: 'board_model' },
      { label: '充电模式', key: 'charge_mode' },
      { label: '工作电压', key: 'work_voltage' },
      { label: '电池规格', key: 'battery_spec' },
      { label: 'PTC保护', key: 'ptc_protection' }
    ]
    const lines = []
    for (const f of legacy) {
      const v = sf[f.key]
      if (v) lines.push(`${f.label}：${v}`)
    }
    if (lines.length) {
      generalRemarksText = lines.map(l =>
        `<div style="margin:0; line-height:1.6;">${l.replace(/</g, '&lt;')}</div>`
      ).join('')
    }
  }
  if (!generalRemarksText) {
    generalRemarksText = '<div style="color:#64748b; font-style:italic;">无</div>'
  }

  // ===== 模块二里找插头图片（右侧展示：图 + 红底白字名称标签，严格对照用户模板）=====
  let plugImgHtml = ''
  let plugLabelHtml = ''
  const plugAccId = sf.plug_accessory_id
  if (plugAccId && accessoryList.value.length) {
    const acc = accessoryList.value.find(a => a.id === plugAccId)
    if (acc && acc.image_url && typeof acc.image_url === 'string' && acc.image_url.startsWith('data:image')) {
      plugImgHtml = `<img src="${acc.image_url}" style="width:140px; height:140px; object-fit:contain; border:1px solid #e2e8f0; border-radius:4px;" />`
      plugLabelHtml = `<div style="background:#e60012; color:#fff; font-weight:700; font-size:11px; text-align:center; padding:2px 6px; margin-top:4px; width:140px; box-sizing:border-box;">${acc.name || '插头'}</div>`
    }
  }

  return `
    <div style="text-align:center; font-size:22pt; font-weight:900; letter-spacing:16px; padding:16px 0; color:#1a1a1a;">采 购 订 货 单</div>

    <div style="display:grid; grid-template-columns:1fr 1fr; gap:0; font-size:11px;">
      <div style="padding:4px 0;"><strong>客户名称：</strong>${[(order.client_country || order.country), (order.client_short_name || order.client_name || '')].filter(Boolean).join(' ')}</div>
      <div style="padding:4px 0;"><strong>制单人：</strong>${userStore.displayName}</div>
      <div style="padding:4px 0;"><strong>采购单号：</strong>${po.po_number || po.po_no || ''}</div>
      <div style="padding:4px 0;"><strong>下单日期：</strong>${orderDate}</div>
      <div style="padding:4px 0;"><strong>交货日期：</strong>${normalizeDateText(subOrder?.delivery_date || po.delivery_date || order.delivery_date)}</div>
      <div style="padding:4px 0;"><strong>发货地址：</strong>${subOrder?.shipping_address || po.shipping_address || ''}</div>
    </div>

    <div style="margin-top:10px; border:${BORDER};">
      <table style="border-collapse:collapse; width:100%; margin:0;">
        <thead><tr>
          <th style="${headStyle} width:40px;">序号</th>
          <th style="${headStyle} width:120px;">供应商型号</th>
          <th style="${headStyle} width:55px;">图片</th>
          <th style="${headStyle} width:60px;">数量</th>
          <th style="${headStyle};" colspan="2">详细规范</th>
          <th style="${headStyle} width:90px;">备注</th>
        </tr></thead>
        <tbody>${detailRows || `<tr><td colspan="7" style="${cellStyle} text-align:center; color:#94a3b8;">暂无明细</td></tr>`}</tbody>
        <tfoot><tr>
          <td style="${cellStyle} text-align:right;" colspan="3"><strong>合计总数量：</strong></td>
          <td style="${cellStyle} text-align:right;"><strong>${totalQty}</strong></td>
          <td style="${cellStyle}" colspan="3"><em>总计台数请核对装箱数与整批出货体积</em></td>
        </tr></tfoot>
      </table>
    </div>

    <table style="border-collapse:collapse; width:100%; margin-top:8px;">
      <tr><td colspan="${plugImgHtml ? 2 : 1}" style="${sectionStyle} border-top:${BORDER};">统一采购备注 (General Purchase Remarks)</td></tr>
      <tr>
        <td style="${cellStyle} background:#fff; white-space:pre-wrap; vertical-align:top; text-align:left;">${generalRemarksText}</td>
        ${plugImgHtml ? `<td style="border:none; padding:6px 8px 6px 0; width:150px; text-align:center; vertical-align:top;">${plugImgHtml}${plugLabelHtml}</td>` : ''}
      </tr>
    </table>

    <table style="border-collapse:collapse; width:100%; margin-top:0;">
      <tr><td style="${sectionStyle} border-top:${BORDER};">包装说明 (Packaging Instructions)</td></tr>
      <tr><td style="${cellStyle} background:#fff; white-space:pre-wrap;">${packagingText ? packagingText.split('\n').map(l => `<div style="margin:0; line-height:1.6;">${(l || '').replace(/</g, '&lt;')}</div>`).join('') : '<span style="color:#64748b; font-style:italic;">无</span>'}</td></tr>
    </table>

    <table style="border-collapse:collapse; width:100%; margin-top:0;">
      <tr><td style="${sectionStyle} border-top:${BORDER};">其他备注 (Other Remarks)</td></tr>
      ${photos.length ? `
      <tr><td style="${cellStyle} background:#fff; padding:8px;">
        <div style="display:flex; flex-wrap:wrap; gap:8px; justify-content:flex-start;">
          ${photos.map(p => `<img src="${p}" style="width:100px; height:100px; object-fit:cover; border:1px solid #cbd5e1; border-radius:4px;" />`).join('')}
        </div>
      </td></tr>` : ''}
      <tr><td style="${cellStyle} background:#fff; white-space:pre-wrap;">${remarkText || '<span style="color:#64748b; font-style:italic;">无</span>'}</td></tr>
    </table>
  `
}

function onPrint() {
  printDocument(previewHtml.value, '采购订货单 - ' + (currentOrder.value?.ref_number || currentOrder.value?.pi_number || ''))
}

// 下载 Excel：调用后端接口，基于上传的 .xlsx 模板填值，100% 保留模板样式
async function onExportExcel() {
  if (!currentOrder.value?.id) {
    ElMessage.warning('请先选择订单')
    return
  }
  downloading.value = true
  try {
    const token = localStorage.getItem('bp_token') || ''
    // 根据来源类型选择 API：样品单走 samples 接口，订单走 orders 接口
    const apiBase = currentOrder.value.ref_type === 'sample' ? 'samples' : 'orders'
    // 子任务单模式：URL 带 sub_index 参数
    const subIdx = currentOrder.value.sub_index !== undefined ? `?sub_index=${currentOrder.value.sub_index}` : ''
    const res = await fetch(`/api/${apiBase}/${currentOrder.value.id}/purchase-order-xlsx${subIdx}`, {
      headers: { Authorization: `Bearer ${token}` }
    })
    if (!res.ok) {
      const errText = await res.text().catch(() => '')
      ElMessage.error('下载失败：' + (errText || res.status))
      return
    }
    const blob = await res.blob()
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = `PurchaseOrder_${currentOrder.value.ref_number || currentOrder.value.pi_number || 'export'}.xlsx`
    document.body.appendChild(a)
    a.click()
    document.body.removeChild(a)
    URL.revokeObjectURL(url)
    ElMessage.success('采购订货单 .xlsx 已下载')
  } catch (e) {
    ElMessage.error('下载失败：' + (e.message || '网络异常'))
  } finally {
    downloading.value = false
  }
}

/* ========== 编辑（组装 production_order JSON 扩展结构） ========== */
// 按子任务单过滤明细行（子任务单模式只显示该供应商的产品）
// 优先用 product_ids 快照（归类后固定，不受产品库 supplier_id 变化影响）
//   - product_ids 非空 → 按 product_id 精确匹配
//   - product_ids 为空 + supplier_id 有值 → 回退按 supplier_id 过滤（旧数据兼容）
//   - 都为空 → 只显示自定义产品
// subOrder 为 null（大任务单）则关联全部产品
// hasNullSupplierGroup：sub_orders 是否包含 supplier_id=null 的组。为 true 时
//   说明自定义产品有专门归属，其他子订单不能再宽松保留 !pid 的行（否则会污染）
function filterItemsBySubOrder(allItems, allExts, productMap, subOrder, subIndex = null, hasNullSupplierGroup = false) {
  let filterFn
  if (!subOrder) {
    // 大任务单：custom 行只保留 _sub_index=null 的（顶层）；普通行全保留
    filterFn = (pid, rowSubIdx) => !pid ? (rowSubIdx === null || rowSubIdx === undefined) : true
  } else {
    const pids = Array.isArray(subOrder.product_ids) ? subOrder.product_ids.filter(Boolean) : []
    if (pids.length > 0) {
      // 优先用 product_ids 快照精确匹配。custom 行：只有明确打了 _sub_index 且属于当前子订单的才保留
      // 关键：hasNullSupplierGroup=true 时不能再宽松保留 null/undefined 的 custom 行（会把"未指定供应商"组的行串过来）
      const idSet = new Set(pids.map(id => Number(id)))
      filterFn = (pid, rowSubIdx) => {
        if (!pid) {
          if (hasNullSupplierGroup) {
            // 自定义行有专门归属：只有明确标记属于本子订单的才留
            return rowSubIdx === subIndex
          }
          // 旧数据：没有 null 组 → 保守保留所有 custom 行（兼容历史数据）
          return rowSubIdx === subIndex || rowSubIdx === null || rowSubIdx === undefined
        }
        return idSet.has(Number(pid))
      }
    } else if (subOrder.supplier_id !== null && subOrder.supplier_id !== undefined) {
      // 旧数据无 product_ids 快照时回退按 supplier_id 过滤
      const sid = Number(subOrder.supplier_id)
      filterFn = (pid, rowSubIdx, itemSupplierId) => {
        if (!pid) {
          if (hasNullSupplierGroup) return rowSubIdx === subIndex
          return rowSubIdx === subIndex || rowSubIdx === undefined
        }
        const itemSid = itemSupplierId !== undefined
          ? Number(itemSupplierId)
          : (pid && productMap[pid] ? Number(productMap[pid].supplier_id) : null)
        return itemSid !== null && itemSid === sid
      }
    } else {
      // supplier_id 为空：本就是"未指定供应商"组，收所有 custom 行
      // 其他子订单已被 hasNullSupplierGroup=true 挡掉，这里不会串
      filterFn = (pid) => !pid
    }
  }
  const hasSnapshot = allExts.length > 0 && allExts[0].model !== undefined
  const extOverrideMap = new Map(
    allExts.filter(e => e.product_id !== null && e.product_id !== undefined)
      .map(e => [Number(e.product_id), e])
  )
  const snapshotImg = (ext) => {
    if (ext.img_url) return ext.img_url
    if (ext.product_id && productMap[ext.product_id]) return productMap[ext.product_id].img_url || ''
    const m = ext.supplier_model || ext.model || ''
    if (!m) return ''
    const hit = Object.values(productMap).find((p) => (p.our_model && p.our_model === m) || p.model === m)
    return hit ? (hit.img_url || '') : ''
  }
  const rows = hasSnapshot
    ? allExts.filter(ext => filterFn(ext.product_id, ext._sub_index ?? null, ext.product_supplier_id)).map((ext, idx) => {
        const prod = resolveProd(ext, productMap)
        return {
          idx,
          product_id: ext.product_id || (prod ? prod.id : null),
          model: ext.model || '',
          supplier_model: prod ? (prod.our_model || '') : (ext.supplier_model || ''),
          qty: Number(ext.qty) || 0,
          img_url: snapshotImg(ext),
          pcs_per_ctn: prod ? (prod.pcs_per_ctn ?? '') : (ext.pcs_per_ctn || ''),
          product_type: prod ? (prod.product_type || '') : (ext.product_type || ''),
          detail_spec: ext.detail_spec || '',
          remark: ext.remark || '',
          _sub_index: ext._sub_index ?? null,
          _custom: !ext.product_id
        }
      })
    : (allItems || []).filter(it => filterFn(it.product_id, null, it.product_supplier_id)).map((it, idx) => {
        const ext = extOverrideMap.get(Number(it.product_id)) || {}
        const prod = resolveProd(it, productMap)
        return {
          idx,
          product_id: it.product_id || (prod ? prod.id : null),
          model: it.model,
          supplier_model: prod ? (prod.our_model || '') : '',
          qty: it.qty,
          img_url: it.img_url || (prod ? (prod.img_url || '') : ''),
          pcs_per_ctn: prod ? (prod.pcs_per_ctn ?? '') : (it.pcs_per_ctn || ''),
          product_type: prod ? (prod.product_type || '') : (it.product_type || ''),
          detail_spec: ext.detail_spec || '',
          remark: ext.remark || '',
          _sub_index: null,
          _custom: false
        }
      })
  // 子任务单模式：按 product_ids 顺序排列，自定义行排在后面（与 PDF/Excel 渲染顺序完全一致）
  if (!subOrder) return rows
  const pids = (Array.isArray(subOrder.product_ids) ? subOrder.product_ids : []).map(Number)
  const rank = new Map(pids.map((p, i) => [p, i]))
  const regular = rows.filter(r => r.product_id)
  const customs = rows.filter(r => !r.product_id)
  regular.sort((a, b) => {
    const ra = rank.has(Number(a.product_id)) ? rank.get(Number(a.product_id)) : 9999
    const rb = rank.has(Number(b.product_id)) ? rank.get(Number(b.product_id)) : 9999
    return ra - rb
  })
  return [...regular, ...customs].map((r, idx) => ({ ...r, idx }))
}

// 切换子任务单时重新过滤明细 + 加载该子任务单的独立字段
// 切换前自动把当前 editingItems 合并回 detailExtsCache 作为草稿，避免未保存的新增行丢失
watch(() => editForm.value.active_sub_index, (newIdx, oldIdx) => {
  // openEdit 重新打开弹窗时会整体重建 editingItems（editingSubIndex 已指向新索引），
  // 此时 watch 是被 editForm 重新赋值触发的，不是用户切换，直接跳过合并，否则会污染缓存
  if (editingSubIndex.value === newIdx) return
  // 1. 离开前：把当前 editingItems 合并回 detailExtsCache（按 _sub_index 替换归属相同的行）
  if (oldIdx !== null && oldIdx !== undefined && editingItems.value.length > 0) {
    const currentEditingPids = new Set(editingItems.value.filter(it => it.product_id).map(it => Number(it.product_id)))
    const newCustomRows = editingItems.value.filter(it => !it.product_id).map(it => ({
      product_id: null,
      model: it.model || '',
      supplier_model: it.supplier_model || '',
      qty: Number(it.qty) || 0,
      img_url: it.img_url || '',
      pcs_per_ctn: it.pcs_per_ctn || '',
      product_type: it.product_type || '',
      detail_spec: it.detail_spec || '',
      remark: it.remark || '',
      _sub_index: oldIdx
    }))
    // 从 detailExtsCache 中去掉当前编辑过的行（同 _sub_index 的 custom + 同 pid 的普通行），再追加新 editing
    const merged = (detailExtsCache.value || []).filter(e => {
      const pid = Number(e.product_id)
      if (e.product_id !== null && e.product_id !== undefined && !Number.isNaN(pid)) {
        return !currentEditingPids.has(pid)
      }
      // custom 行：去掉属于 oldIdx 的（会用新的替换）
      return e._sub_index !== oldIdx
    })
    // 普通行也从 editingItems 里抽出来追回去（保持最新值）
    const newRegularRows = editingItems.value.filter(it => it.product_id).map(it => ({
      product_id: it.product_id,
      model: it.model || '',
      supplier_model: it.supplier_model || '',
      qty: Number(it.qty) || 0,
      img_url: it.img_url || '',
      pcs_per_ctn: it.pcs_per_ctn || '',
      product_type: it.product_type || '',
      detail_spec: it.detail_spec || '',
      remark: it.remark || '',
      _sub_index: null
    }))
    detailExtsCache.value = [...merged, ...newRegularRows, ...newCustomRows]
  }
  if (newIdx === null || newIdx === undefined) return
  const sub = editForm.value.sub_orders?.[newIdx]
  if (!sub) return
  editForm.value.po_number = sub.po_number || sub.sub_contract_no || editForm.value.po_number
  const fields = readSubFields(sub, originalPoCache.value || {})
  Object.assign(editForm.value, fields)
  const hasNullGroup = (editForm.value.sub_orders || []).some(s => !s.supplier_id)
  editingItems.value = filterItemsBySubOrder(
    detailItemsCache.value,
    detailExtsCache.value,
    productMapCache.value,
    sub,
    newIdx,
    hasNullGroup
  )
  editingSubIndex.value = newIdx
})

async function openEdit(row) {
  try {
    const detail = row.ref_type === 'sample'
      ? await getSample(row.id)
      : await getOrder(row.id)
    editingOrderId.value = row.id
    editingRefType.value = row.ref_type
    const po = parseDoc(detail.production_order)
    originalPoCache.value = po ? { ...po } : {}
    const refNo = row.ref_number || detail.pi_number || detail.sample_number || ''

    // 子任务单模式：行 is_sub 时携带 sub_order；行 is_parent 时取 sub_orders 数组
    const subOrders = Array.isArray(po.sub_orders) ? po.sub_orders : []
    const isSub = !!(row.is_sub && row.sub_order)
    const subOrder = isSub ? row.sub_order : null

    // 分页拉全产品库建映射，取供应商型号
    const productMap = await fetchAllProductsMap()

    // 加载产品配置类型（用于模块二动态字段）
    try {
      const pcd = await listProductConfigs({ page: 1, pageSize: 100 })
      productConfigTypes.value = pcd.list || []
    } catch { productConfigTypes.value = [] }

    const exts = po.item_extensions || []
    // 缓存用于子任务单切换时重新过滤
    detailItemsCache.value = detail.items || []
    // 关键：缓存必须始终是全量行（覆盖所有子订单），否则切换子订单时其他子订单的行会丢失。
    // 后端默认不写 item_extensions，为空时从 DB 明细派生一份全量快照。
    const hasSnapshot = exts.length > 0 && exts[0] && exts[0].model !== undefined
    // 重新生成后 exts 可能只包含 detail_spec/remark 覆盖字段，按 product_id 合并到最新源单明细
    const extOverrideMap = new Map(
      exts.filter(e => e.product_id !== null && e.product_id !== undefined)
        .map(e => [Number(e.product_id), e])
    )
    detailExtsCache.value = hasSnapshot
      ? exts
      : (detail.items || []).map(it => {
          const prod = resolveProd(it, productMap)
          const ext = extOverrideMap.get(Number(it.product_id)) || {}
          return {
            product_id: it.product_id || null,
            model: it.model || '',
            supplier_model: prod ? (prod.our_model || '') : (it.supplier_model || ''),
            qty: Number(it.qty) || 0,
            img_url: it.img_url || '',
            pcs_per_ctn: prod ? (prod.pcs_per_ctn ?? '') : (it.pcs_per_ctn || ''),
            product_type: prod ? (prod.product_type || '') : (it.product_type || ''),
            detail_spec: ext.detail_spec || '',
            remark: ext.remark || '',
            _sub_index: null
          }
        })
    productMapCache.value = productMap

    // 按子任务单过滤明细（大任务单 subOrder 为 null 时全部显示；subIndex 用于 custom 行归属）
    // 注意：始终从全量缓存过滤，保证编辑视图与缓存同源
    const hasNullGroup = (subOrders || []).some(s => !s.supplier_id)
    editingItems.value = filterItemsBySubOrder(detail.items || [], detailExtsCache.value, productMap, subOrder, isSub ? row.sub_index : null, hasNullGroup)
    // 标记 editingItems 归属的子订单，供 watch 区分"重新打开弹窗"与"用户切换"
    editingSubIndex.value = isSub ? row.sub_index : null
    // 对非自定义行，detail_spec 为空时自动填充产品类型对应的配置模板
    editingItems.value.forEach(row => {
      if (!row._custom && !row.detail_spec) {
        const tpl = buildDetailSpecTemplate(row.product_type)
        if (tpl) row.detail_spec = tpl
      }
    })

    editForm.value = {
      po_number: subOrder
        ? (subOrder.po_number || subOrder.sub_contract_no)
        : (po.po_number || po.po_no || (refNo + 'PO')),
      is_sub: isSub,
      // 子任务单模式：保留 sub_order.supplier_id（不显示选择字段）；大任务单：保留订单原 supplier_id
      supplier_id: subOrder?.supplier_id || detail.supplier_id || null,
      // 交货日期优先取任务单自己的（子任务单 > 顶层），老数据回退源单
      delivery_date: normalizeDateText(subOrder?.delivery_date || po.delivery_date) || normalizeDateText(detail.delivery_date),
      // 子任务单独立字段：优先从 subOrder 读取（保证两个子合同独立），回退到顶层 po
      ...readSubFields(subOrder, po),
      // 子任务单数组（多供应商拆分时使用）
      sub_orders: subOrders,
      active_sub_index: isSub ? row.sub_index : null
    }
    // 回显：纯日期同步到日历，文字则保留原文
    deliveryPickerValue.value = /^\d{4}-\d{2}-\d{2}$/.test(editForm.value.delivery_date)
      ? editForm.value.delivery_date
      : ''
    editVisible.value = true
  } catch { /* 拦截器 */ }
}

// 添加自定义明细行：标记所属子任务单 _sub_index，避免切换子任务单时泄漏
function addItemRow() {
  editingItems.value.push({
    idx: editingItems.value.length,
    product_id: null,
    model: '',
    supplier_model: '',
    qty: 0,
    img_url: '',
    pcs_per_ctn: '',
    detail_spec: '',
    remark: '',
    _custom: true,
    _sub_index: editForm.value.is_sub ? editForm.value.active_sub_index : null
  })
}

// 根据产品类型生成详细规范模板文本
// spec_fields 为纯文本模板字符串，有内容直接使用；为空回退 config_fields（兼容旧数据）
function buildDetailSpecTemplate(productType) {
  if (!productType) return ''
  const cfg = productConfigTypes.value.find(t => t.product_type === productType)
  if (!cfg) return ''
  // 新格式: spec_fields 为非空字符串，直接作为模板返回
  if (cfg.spec_fields && typeof cfg.spec_fields === 'string' && cfg.spec_fields.trim()) {
    return cfg.spec_fields
  }
  // 回退: 旧数据无 spec_fields 时用 config_fields 生成
  const fields = Array.isArray(cfg.config_fields) ? cfg.config_fields : []
  if (!fields.length) return ''
  return fields.map((f, i) => `${i + 1}. ${f.label}:`).join('\n')
}

// 主动填充/覆盖详细规范模板
function fillDetailSpecTemplate(row) {
  const tpl = buildDetailSpecTemplate(row.product_type)
  row.detail_spec = tpl
}

// 聚焦时若为空自动填充模板（不覆盖已填内容）
function ensureDetailSpecTemplate(row) {
  if (row._custom) return
  if (row.detail_spec) return
  const tpl = buildDetailSpecTemplate(row.product_type)
  if (tpl) row.detail_spec = tpl
}

async function onSave() {
  if (!editForm.value.po_number) return ElMessage.warning('请填写采购订货单编号')
  if (!editForm.value.delivery_date) return ElMessage.warning('请填写交货日期')
  if (!editingItems.value.length) return ElMessage.warning('产品明细至少保留一行')

  saving.value = true
  try {
    const origPo = originalPoCache.value || {}
    const isSub = !!editForm.value.is_sub
    const subOrders = Array.isArray(editForm.value.sub_orders) ? editForm.value.sub_orders : []
    const activeIdx = editForm.value.active_sub_index
    const pMap = productMapCache.value || {}

    // 明细行快照：含型号/数量（支持增删行），预览/打印与 Excel 下载按此快照渲染
    // 自定义行必须带 _sub_index，用于严格归属到所属子任务单
    const editedExts = editingItems.value.map(it => ({
      product_id: it.product_id || null,
      model: it.model || '',
      supplier_model: it.supplier_model || '',
      qty: Number(it.qty) || 0,
      img_url: typeof it.img_url === 'string' && it.img_url.startsWith('data:image') ? it.img_url : '',
      pcs_per_ctn: it.pcs_per_ctn || '',
      product_type: it.product_type || '',
      detail_spec: it.detail_spec || '',
      remark: it.remark || '',
      _sub_index: it._sub_index ?? null
    }))

    // ===== 关键：把当前 editingItems 先合并进 detailExtsCache =====
    // watch 切换子任务单时会自动合并，但"没切换直接保存"时 watch 没触发。
    // 另外：首次保存时 production_order 还没有 item_extensions（后端生成时不写这个字段），
    // 必须以 DB 明细为基准派生全量快照，否则会清掉其他子任务单的行。
    const currentPids = new Set(editedExts.filter(e => e.product_id).map(e => Number(e.product_id)))
    // 基准快照：优先用会话缓存；缓存为空则从 DB 明细派生（覆盖首次保存场景）
    let baseExts = Array.isArray(detailExtsCache.value) && detailExtsCache.value.length > 0
      ? detailExtsCache.value
      : (detailItemsCache.value || []).map(it => {
          const prod = resolveProd(it, pMap)
          return {
            product_id: it.product_id || (prod ? prod.id : null) || null,
            model: it.model || '',
            supplier_model: prod ? (prod.our_model || '') : (it.supplier_model || ''),
            qty: Number(it.qty) || 0,
            img_url: typeof it.img_url === 'string' && it.img_url.startsWith('data:image') ? it.img_url : (it.img_url || ''),
            pcs_per_ctn: prod ? (prod.pcs_per_ctn ?? '') : (it.pcs_per_ctn || ''),
            product_type: prod ? (prod.product_type || '') : (it.product_type || ''),
            detail_spec: '',
            remark: '',
            _sub_index: null
          }
        })
    const cache = baseExts.filter(e => {
      const pid = Number(e.product_id)
      if (e.product_id !== null && e.product_id !== undefined && !Number.isNaN(pid)) {
        return !currentPids.has(pid)  // 去掉同 pid 的普通行（用 editedExts 里的更新）
      }
      return e._sub_index !== activeIdx  // 去掉归属当前子任务单的 custom 行
    })
    // 给 editedExts 里没 _sub_index 的 custom 行强制打上 activeIdx
    const finalEdited = editedExts.map(e => {
      if (!e.product_id && (e._sub_index === null || e._sub_index === undefined)) {
        return { ...e, _sub_index: activeIdx }
      }
      return e
    })

    // ===== 组装最终 item_extensions =====
    // 子任务单模式：按"子任务单顺序 → 该单 product_ids 顺序 → 该单自定义行"重排，
    // 保证每个子任务单在预览/Excel 里的行顺序与编辑弹窗完全一致（序号不会上移）
    let item_extensions
    if (isSub) {
      const merged = [...cache, ...finalEdited]
      // 当前子任务单的 product_ids 以编辑后的顺序为准
      const activePids = finalEdited.filter(e => e.product_id).map(e => Number(e.product_id))
      if (subOrders[activeIdx]) subOrders[activeIdx].product_ids = activePids
      const ordered = []
      const used = new Set()
      const pushRow = (row) => {
        const key = row.product_id ? `p-${row.product_id}` : `c-${row._sub_index}-${ordered.length}`
        if (used.has(key)) return
        used.add(key)
        ordered.push(row)
      }
      const allSubs = subOrders.map((so, i) => ({ so, i }))
      const idxOrder = allSubs.some(x => x.i === activeIdx)
        ? allSubs
        : [...allSubs, { so: null, i: activeIdx }]
      for (const { so, i } of idxOrder) {
        const pids = i === activeIdx
          ? activePids
          : (Array.isArray(so?.product_ids) ? so.product_ids.map(Number) : [])
        // 普通行：按该子任务单的 product_ids 顺序
        for (const pid of pids) {
          const row = merged.find(e => e.product_id && Number(e.product_id) === pid)
          if (row) pushRow(row)
        }
        // 自定义行：只归属 _sub_index === 该子任务单的行
        merged
          .filter(e => !e.product_id && (e._sub_index ?? null) === i)
          .forEach(pushRow)
      }
      // 兜底：未被任何子任务单收录的行（旧数据 product_ids 缺失等）按原顺序追加
      merged.forEach(e => {
        if (e.product_id && used.has(`p-${e.product_id}`)) return
        if (!e.product_id && ordered.includes(e)) return
        ordered.push(e)
      })
      item_extensions = ordered
      detailExtsCache.value = ordered.slice()
    } else {
      // 大任务单：直接用 editedExts（顶层独立）
      item_extensions = finalEdited.map(e => e.product_id ? e : { ...e, _sub_index: null })
      detailExtsCache.value = item_extensions.slice()
    }

    // 构造子任务单独立字段对象（模块3+4合并后只保留 plug_photos 和 remark_note）
    // 从多行文本解析回 product_config_data
    const configTypes = editForm.value.product_config_types || []
    const parsedConfigData = parseConfigTextToData(
      editForm.value.product_config_text || '',
      productConfigTypes.value,
      configTypes
    )
    const perSubData = {
      product_config_types: configTypes,
      product_config_data: parsedConfigData,
      product_config_text: editForm.value.product_config_text || '',
      plug_photos: (editForm.value.plug_photos || []).filter((p) => typeof p === 'string' && p.startsWith('data:image')),
      remark_note: editForm.value.remark_note,
      packaging_note: editForm.value.packaging_note || '',
      shipping_address: editForm.value.shipping_address || '',
      // 单选插头 → 存 JSON 数组（后端 Excel 渲染按 accessories_ids[] 处理）
      accessories_ids: editForm.value.plug_accessory_id ? [editForm.value.plug_accessory_id] : []
    }

    // 多供应商：把当前编辑的独立字段写入 sub_orders[active_sub_index]，顶层保留原值（保证两个子合同独立）
    if (subOrders.length > 0 && isSub) {
      const idx = editForm.value.active_sub_index
      if (idx !== null && idx !== undefined && subOrders[idx]) {
        Object.assign(subOrders[idx], perSubData, {
          // 子任务单自己的采购合同编号（如 MT26001PO1）
          po_number: editForm.value.po_number || subOrders[idx].po_number || '',
          // 子任务单自己的交货日期（不写回源单，也不影响其它子任务单）
          delivery_date: editForm.value.delivery_date,
          // product_ids 保持原样（辅助追踪），真正过滤靠 supplier_id
          product_ids: editedExts.map(e => e.product_id).filter(Boolean)
        })
      }
    }

    await (editingRefType.value === 'sample' ? updateSample : updateOrder)(editingOrderId.value, {
      production_order: {
        // 结构字段：保留多供应商拆分（缺失会覆盖丢失）
        po_no: origPo.po_no || '',
        is_parent: subOrders.length > 0,
        sub_orders: subOrders,
        po_number: subOrders.length > 0
          ? (origPo.po_number || origPo.po_no || '')
          : editForm.value.po_number,
        // 供应商信息：单供应商时保留在顶层（列表展示需要），多供应商时各子任务单各自持有
        ...(subOrders.length === 0 ? {
          supplier_id: origPo.supplier_id || editForm.value.supplier_id || null,
          supplier_name: origPo.supplier_name || ''
        } : {}),
        // 子任务单模式：顶层不写当前子任务单的独立字段（已写入 sub_orders[idx]），保留原顶层值避免覆盖另一个子合同
        // 大任务单模式（单供应商）：独立字段写入顶层
        ...((!isSub || subOrders.length === 0) ? perSubData : readSubFields(origPo, {})),
        // 交货日期：无子任务单时存顶层；多供应商时各子任务单各自持有，避免互相覆盖
        ...(subOrders.length === 0 ? { delivery_date: editForm.value.delivery_date } : {}),
        item_extensions
      }
    })
    ElMessage.success('采购订货单已保存')
    editVisible.value = false
    loadList()
  } catch { /* 拦截器 */ }
  finally { saving.value = false }
}

onMounted(() => { loadList(); loadOptions(); loadAccessories() })
</script>

<style scoped>
.page-header { margin-bottom: 14px; }
.page-title { font-size: 18px; font-weight: 700; color: #0f172a; margin: 0; }
/* 电源线/插头实物照片上传 */
.plug-photos-wrap { display: flex; flex-wrap: wrap; gap: 10px; align-items: center; }
.plug-photo-thumb { position: relative; width: 88px; height: 88px; border: 1px solid #e2e8f0; border-radius: 6px; overflow: hidden; background: #f8fafc; }
.plug-photo-thumb img { width: 100%; height: 100%; object-fit: cover; display: block; }
.plug-photo-del { position: absolute; top: 0; right: 0; background: rgba(255, 255, 255, 0.9); border-radius: 0 0 0 6px; }
.plug-photo-add { width: 88px; height: 88px; display: flex; align-items: center; justify-content: center; font-size: 12px; color: #64748b; border: 1px dashed #cbd5e1; border-radius: 6px; cursor: pointer; background: #f8fafc; }
.plug-photo-add:hover { border-color: #f59e0b; color: #f59e0b; }
.sub-text { font-size: 11px; color: #94a3b8; }
.ext-toolbar { display: flex; gap: 10px; align-items: center; margin-bottom: 8px; }
.ext-hint { font-size: 11px; color: #94a3b8; }

.doc-toolbar { display: flex; gap: 8px; margin-bottom: 10px; }
.doc-page { background: white; padding: 25px 30px; font-size: 11px; color: #0f172a; line-height: 1.5; border: 1px solid #cbd5e1; border-radius: 4px; box-shadow: 0 1px 3px rgba(0,0,0,0.1); }
.doc-page table { font-size: 11px; margin: 0; width: 100%; border-collapse: collapse; }
.doc-page th, .doc-page td { border: 1px solid #0f172a; padding: 6px 8px; }
.doc-page th { background: #f1f5f9; }

@media print {
  :deep(.no-print) { display: none !important; }
  :deep(.el-dialog__header), :deep(.el-dialog__footer) { display: none !important; }
}
</style>
