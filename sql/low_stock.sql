SELECT st.store_code,
       p.name,
       i.on_hand_qty,
       i.reorder_point,
       i.reorder_point - i.on_hand_qty AS short_by
FROM retail.inventory_snapshot i
JOIN retail.product p ON p.product_id = i.product_id
JOIN retail.store  st ON st.store_id  = i.store_id
WHERE i.on_hand_qty < i.reorder_point;