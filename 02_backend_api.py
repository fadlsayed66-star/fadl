.suppliers.values())
    if type:
        suppliers = [s for s in suppliers if s["type"] == type]
    return suppliers

@app.get("/api/suppliers/{supplier_id}")
async def get_supplier(supplier_id: int, current_user: dict = Depends(get_current_user)):
    supplier = db.suppliers.get(supplier_id)
    if not supplier:
        raise HTTPException(status_code=404, detail="Supplier not found")
    return supplier

@app.post("/api/suppliers")
async def create_supplier(supplier: dict, current_user: dict = Depends(get_current_user)):
    s_id = db._next_id('suppliers')
    supplier["id"] = s_id
    supplier["company_id"] = current_user["company_id"]
    supplier["created_at"] = datetime.now()
    db.suppliers[s_id] = supplier
    return supplier

# ============================================================
# API Endpoints - التكامل بين الوحدات
# ============================================================
@app.post("/api/contracts/{contract_id}/generate-ipc")
async def generate_ipc_from_contract(
    contract_id: int,
    ipc_period_from: date,
    ipc_period_to: date,
    current_user: dict = Depends(get_current_user)
):
    """توليد مستخلص جديد من بيانات العقد والتنفيذ"""
    contract = db.contracts.get(contract_id)
    if not contract:
        raise HTTPException(status_code=404, detail="Contract not found")

    # حساب الكميات المنفذة من تقارير التنفيذ
    project_id = contract["project_id"]
    daily_reports = [r for r in db.daily_reports.values() if r["project_id"] == project_id 
                     and r["report_date"] >= ipc_period_from and r["report_date"] <= ipc_period_to]

    # تجميع الكميات المنفذة حسب بند BOQ
    executed_quantities = {}
    for report in daily_reports:
        for item in db.daily_report_items.values():
            if item["daily_report_id"] == report["id"] and item["boq_item_id"]:
                if item["boq_item_id"] not in executed_quantities:
                    executed_quantities[item["boq_item_id"]] = 0
                executed_quantities[item["boq_item_id"]] += item["actual_quantity"]

    ipc_id = db._next_id('interim_payments')
    ipc_number = f"IPC-{ipc_id:03d}"

    gross = 0
    for boq_id, qty in executed_quantities.items():
        boq = db.boq_items.get(boq_id)
        if boq:
            gross += qty * boq["unit_price"]

    previous_total = sum(p["this_ipc_amount"] for p in db.interim_payments.values() 
                        if p["contract_id"] == contract_id)

    retention = gross * (contract["retention_percent"] / 100)
    advance_ded = min(gross * 0.15, contract["advance_payment_amount"] - contract["advance_deducted"])
    deductions = retention + advance_ded
    net = gross - deductions

    new_ipc = {
        "id": ipc_id, "project_id": project_id, "contract_id": contract_id,
        "ipc_number": ipc_number, "ipc_period_from": ipc_period_from,
        "ipc_period_to": ipc_period_to, "submission_date": date.today(),
        "approval_date": None, "gross_amount": gross,
        "previous_ipc_amount": previous_total, "this_ipc_amount": gross,
        "retention_amount": retention, "advance_deduction": advance_ded,
        "penalties": 0, "other_deductions": 0, "total_deductions": deductions,
        "net_amount": net, "status": "draft", "approved_by": None,
        "paid_amount": 0, "paid_date": None, "payment_reference": None,
        "notes": f"Auto-generated from {len(daily_reports)} daily reports",
        "created_by": current_user["id"], "created_at": datetime.now()
    }
    db.interim_payments[ipc_id] = new_ipc

    # إنشاء بنود المستخلص
    for boq_id, qty in executed_quantities.items():
        boq = db.boq_items.get(boq_id)
        if boq:
            item_id = db._next_id('ipc_items')
            db.ipc_items[item_id] = {
                "id": item_id, "interim_payment_id": ipc_id,
                "boq_item_id": boq_id, "previous_quantity": boq["executed_quantity"],
                "current_quantity": qty, "total_executed": boq["executed_quantity"] + qty,
                "unit_price": boq["unit_price"], "current_amount": qty * boq["unit_price"],
                "previous_amount": boq["executed_quantity"] * boq["unit_price"],
                "total_amount": (boq["executed_quantity"] + qty) * boq["unit_price"],
                "percent_complete": ((boq["executed_quantity"] + qty) / boq["quantity"]) * 100
            }

            # تحديث BOQ
            boq["executed_quantity"] += qty
            boq["remaining_quantity"] -= qty

    return new_ipc

@app.post("/api/interim-payments/{ipc_id}/create-journal-entry")
async def create_journal_from_ipc(ipc_id: int, current_user: dict = Depends(get_current_user)):
    """إنشاء قيد محاسبي من المستخلص المعتمد"""
    ipc = db.interim_payments.get(ipc_id)
    if not ipc:
        raise HTTPException(status_code=404, detail="IPC not found")
    if ipc["status"] != "approved":
        raise HTTPException(status_code=400, detail="IPC must be approved first")

    entry_id = db._next_id('journal_entries')
    entry_num = f"JE-{entry_id:06d}"

    # إيجاد حسابات المشروع
    project_accounts = {
        "receivable": 2,  # العملاء
        "revenue": 13,    # إيرادات المقاولات
        "retention": 10,  # الاستقطاعات
        "advance": 9      # السلف
    }

    lines = [
        {"account_id": project_accounts["receivable"], "debit": ipc["net_amount"], "credit": 0, 
         "description": f"مستحقات العميل - {ipc['ipc_number']}", "project_id": ipc["project_id"]},
        {"account_id": project_accounts["retention"], "debit": ipc["retention_amount"], "credit": 0,
         "description": f"استقطاع ضمان - {ipc['ipc_number']}", "project_id": ipc["project_id"]},
        {"account_id": project_accounts["advance"], "debit": ipc["advance_deduction"], "credit": 0,
         "description": f"استقطاع سلفة - {ipc['ipc_number']}", "project_id": ipc["project_id"]},
        {"account_id": project_accounts["revenue"], "debit": 0, "credit": ipc["gross_amount"],
         "description": f"إيرادات المقاولات - {ipc['ipc_number']}", "project_id": ipc["project_id"]}
    ]

    new_entry = {
        "id": entry_id, "company_id": current_user["company_id"],
        "entry_number": entry_num, "entry_date": date.today(),
        "reference_type": "ipc", "reference_id": ipc_id,
        "description": f"قيد محاسبي تلقائي للمستخلص {ipc['ipc_number']}",
        "total_debit": ipc["gross_amount"], "total_credit": ipc["gross_amount"],
        "is_posted": False, "posted_by": None, "posted_at": None,
        "created_by": current_user["id"], "created_at": datetime.now()
    }
    db.journal_entries[entry_id] = new_entry

    for line in lines:
        line_id = db._next_id('journal_entry_lines')
        db.journal_entry_lines[line_id] = {
            "id": line_id, "journal_entry_id": entry_id,
            "account_id": line["account_id"], "debit": line["debit"],
            "credit": line["credit"], "description": line["description"],
            "cost_center": None, "project_id": line["project_id"]
        }

    return {"journal_entry_id": entry_id, "entry_number": entry_num, "lines_count": len(lines)}

@app.post("/api/purchase-orders/{po_id}/receive")
async def receive_po(po_id: int, items_received: List[dict], current_user: dict = Depends(get_current_user)):
    """استلام أمر شراء وتحديث المخزون"""
    po = db.purchase_orders.get(po_id)
    if not po:
        raise HTTPException(status_code=404, detail="PO not found")

    for received in items_received:
        po_item = db.po_items.get(received["po_item_id"])
        if not po_item:
            continue

        received_qty = received["quantity"]
        po_item["received_quantity"] += received_qty

        # إنشاء حركة مخزنية
        movement_id = db._next_id('stock_movements')
        db.stock_movements[movement_id] = {
            "id": movement_id, "warehouse_id": 1,  # المخزن الرئيسي
            "inventory_item_id": received.get("inventory_item_id"),
            "po_id": po_id, "project_id": po["project_id"],
            "movement_type": "receipt", "reference_no": po["po_number"],
            "quantity": received_qty, "unit_cost": po_item["unit_price"],
            "total_cost": received_qty * po_item["unit_price"],
            "notes": f"استلام من أمر شراء {po['po_number']}",
            "created_by": current_user["id"], "created_at": datetime.now()
        }

        # تحديث المخزون
        if received.get("inventory_item_id"):
            inv_item = db.inventory_items.get(received["inventory_item_id"])
            if inv_item:
                inv_item["current_stock"] += received_qty
                inv_item["last_purchase_price"] = po_item["unit_price"]

    # تحديث حالة PO
    all_received = all(item["received_quantity"] >= item["quantity"] for item in db.po_items.values() if item["po_id"] == po_id)
    some_received = any(item["received_quantity"] > 0 for item in db.po_items.values() if item["po_id"] == po_id)

    if all_received:
        po["status"] = "received"
    elif some_received:
        po["status"] = "partially_received"

    return {"po_id": po_id, "status": po["status"], "items_received": len(items_received)}

# ============================================================
# Health Check
# ============================================================
@app.get("/health")
async def health_check():
    return {"status": "healthy", "timestamp": datetime.now(), "version": "1.0.0"}

# ============================================================
# تشغيل التطبيق
# ============================================================
if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)
