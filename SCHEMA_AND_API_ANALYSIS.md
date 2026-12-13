# Peramman Parcel Service — Frontend, Backend & PostgreSQL Schema Analysis

This document audits **every Flutter screen & model**, maps it to **PostgreSQL (`Peramman Local → parcel`, `database/01_schema.sql`)**, identifies **exact root causes** of data disappearing on refresh, and lists proposed schema/API alignments for your approval before making changes.

---

## 1. Root Causes Found (Why Data Disappeared or Broke on Refresh)

1. **JSON Key Casing Mismatch (`snake_case` in Flutter vs `camelCase` in FastAPI):**
   - Flutter `models.dart` `fromJson()` expects **`snake_case`** keys:
     - `AppUser.fromJson`: `branch_id`, `branch_name`, `branch_code`, `parent_manager_id`, `parent_manager_name`, `assigned_shop_name`, `last_login_at`
     - `BranchModel.fromJson`: `operating_hours`
     - `ShopModel.fromJson`: `shop_code`, `owner_name`, `pickup_hours`, `branch_id`, `branch_name`, `manager_id`, `manager_name`
     - `ReceiverModel.fromJson`: `default_address`
     - `PricingConfigModel.fromJson`: `product_types` (comma-separated String), `small_rate`, `medium_rate`, `large_rate`, `collection_charge`, `max_weight_kg`, `min_charge`, `max_dimensions_cm`
     - `MessageTemplateModel.fromJson`: `manager_label`, `sms_whatsapp_enabled`, `trigger_events`, `template_body`
     - `ParcelModel.fromJson`: `parcel_code`, `tracking_id`, `qr_payload`, `entry_type`, `branch_id`, `source_name`, `sender_name`, `sender_mobile`, `sender_address`, `receiver_name`, `receiver_mobile`, `destination_type`, `destination_name`, `destination_address`, `product_type`, `weight_kg`, `dimensions_cm`, `base_charge`, `additional_charge`, `total_charge`, `manager_id`, `manager_name`, `collector_id`, `collector_name`, `collector_phone`, `created_at`, `updated_at`
     - `ParcelStatusEntry.fromJson`: `actor_name`, `qr_scanned`, `created_at`
     - `NotificationModel.fromJson`: `target_role`, `created_at`, `parcel_tracking_id`
   - `backend/main.py` serializers were returning **`camelCase`** (`branchId`, `parentManagerId`, `trackingId`, `qrPayload`, `collectorId`, etc.).
   - **Result:** On every browser refresh (`syncFromBackend()`), Flutter parsed `branchId == null`, `parentManagerId == null`, `shopCode == ''`, `trackingId == ''`, `qrPayload == ''` — making Managers, Collectors, Shops, and Parcels appear missing or unlinked.

2. **`409 Conflict` on Duplicate Phone / Login ID (`POST /api/v1/users`):**
   - Server log confirmed `POST /api/v1/users` returned `409 Conflict` when a duplicate `login_id` or `phone` was submitted, so those records were rejected by PostgreSQL and vanished on refresh.

3. **Async vs Sync Mutations in Remaining Flows:**
   - `addBranch`, `updateBranch`, `deleteBranch`, `createShop`, `updateShop`, `deleteShop`, `createHub`, `toggleUserStatus`, `deleteUser`, `updatePricing`, `updateMessageTemplate` in `app_state.dart` still use fire-and-forget `_enqueueSync(...)` instead of awaiting the backend and surfacing DB errors.

---

## 2. Frontend Screen & Input Field → PostgreSQL Table Mapping

### A. Authentication & Profile
| Screen | Input Fields / Actions | Target PostgreSQL Table(s) | Status / Gap |
|---|---|---|---|
| `LoginScreen` | Role, Login ID / Email, Password, Remember Me | `users`, `roles` | Working; Admin-created `login_id` & `password_hash` (`bcrypt`) used for Manager/Collector login. |
| `ForgotPasswordScreen` / `ResetPasswordScreen` | Contact (email/mobile), OTP, New Password | `users`, `password_reset_otps` | Mapped; OTP email/SMS delivery is stubbed (no external gateway yet). |
| `AdminProfileScreen` / `ManagerProfileScreen` / `CollectorEditProfileScreen` | Name (Admin only), Email, Phone | `users` | Mapped (`PUT /api/v1/profile`). |
| `AdminChangePasswordScreen` / `ManagerChangePasswordScreen` / `CollectorChangePasswordScreen` | Current Password, New Password | `users` | Mapped (`POST /api/v1/auth/change-password`). |

### B. Branches / Offices (Admin)
| Screen | Input Fields / Actions | Target PostgreSQL Table(s) | Status / Gap |
|---|---|---|---|
| `AdminBranchesScreen` / `AdminBranchDetailsScreen` | List, Toggle Active/Inactive, Delete (dependency-safe) | `offices`, `office_tracking_counters` | Mapped; `operating_hours` needs `snake_case` key. |
| `AdminCreateBranchStep1Screen` / `AdminEditBranchScreen` | Name, Code, Status, Phone, Email, Address, City, Pincode | `offices` | **Schema Gap:** `offices` only has `(id, code, name, address, is_active)`. `phone`, `email`, `city`, `pincode`, `operating_hours` are not persisted in DB yet. |

### C. Users — Managers & Collectors (Admin Only)
| Screen | Input Fields / Actions | Target PostgreSQL Table(s) | Status / Gap |
|---|---|---|---|
| `AdminUserManagementScreen` | Search, Create Manager (Name, Phone, Login ID, Password, Branch, Shop), Toggle Status | `users`, `roles`, `offices` | **Serializer Gap:** `branch_id`, `branch_name`, `branch_code`, `parent_manager_id` must be `snake_case`. |
| `AdminAddEditManagerScreen` / `AdminManagerDetailsScreen` | Name, Phone, Login ID, Password, Branch, Assigned Shop, Status, Delete | `users`, `crackers_shops` | **Gap:** `assigned_shop_name` is not linked back to `crackers_shops.manager_id` on save. |
| `AdminAddEditCollectorScreen` / `AdminCollectorDetailsScreen` | Name, Phone, Login ID, Password, Branch, Parent Manager, Status, Delete | `users` | Working once `snake_case` keys are fixed; PostgreSQL trigger enforces Collector's Manager belongs to same office. |

### D. Crackers Shops & Hubs (Admin)
| Screen | Input Fields / Actions | Target PostgreSQL Table(s) | Status / Gap |
|---|---|---|---|
| `AdminShopManagementScreen` / `AdminAddEditShopScreen` / `AdminAssignShopsStep4Screen` | Shop Code, Name, Owner Name, Phone, Address, Pickup Hours, Branch, Manager, Status | `crackers_shops` | **Serializer Gap:** `shop_code`, `owner_name`, `pickup_hours`, `branch_id`, `manager_id` must be `snake_case`; `pickup_hours` string should parse into `pickup_from`/`pickup_to`. |
| `AdminHubManagementScreen` | Hub Name, Location/City, Phone, Address, Toggle Status | `hubs` | **Schema Gap:** `hubs` has no `location` column (currently inferred from `name`). |

### E. Pricing & Message Templates (Admin)
| Screen | Input Fields / Actions | Target PostgreSQL Table(s) | Status / Gap |
|---|---|---|---|
| `AdminPricingConfigScreen` | Product Types, Small/Medium/Large Rate, Collection Charge, Max Weight, Min Charge, Max Dimensions | `product_types`, `parcel_categories`, `pricing_configs`, `rate_slabs` | **Gap:** Backend returns `productTypes` as a List & camelCase; `collection_charge`, `max_weight_kg`, `max_dimensions_cm` are not persisted to DB yet. |
| `AdminMessageConfigScreen` | Template Toggle (SMS/WhatsApp), Trigger Events, Template Body | `message_templates` | **Gap:** `message_templates` lacks `trigger_events` column; serializer must return `manager_label`, `sms_whatsapp_enabled`, `trigger_events`, `template_body`. |

### F. Parcels, QR Scanning & Notifications (Manager, Collector, Admin)
| Screen | Input Fields / Actions | Target PostgreSQL Table(s) | Status / Gap |
|---|---|---|---|
| `ManagerRegisterParcelScreen` → `Charges` → `AssignCollector` → `ConfirmParcel` | Entry Type, Branch, Shop, Sender, Receiver, Destination (Hub/Chennai), Product Type, Description, Qty, Weight, Dimensions, Category, Collector | `parcels`, `parcel_status_history`, `receivers`, `office_tracking_counters` | **Serializer Gap:** All keys must be `snake_case`. Also check `status_transitions` when Collector scans `ASSIGNED` → `COLLECTED` (`01_schema.sql` currently requires `PACKED` by `ADMIN` in between!). |
| `CollectorQrScannerScreen` / `ManagerQrScannerScreen` | Camera / Manual QR Verify + Stage Update + Scan Location | `parcels`, `parcel_status_history`, `status_transitions`, `status_roles` | **Trigger Rule Check:** In `01_schema.sql`, `ASSIGNED -> PACKED` is `ADMIN` only, and `PACKED -> COLLECTED` is `COLLECTOR`. If Collector scans an `ASSIGNED` parcel directly to `COLLECTED` or `DISPATCHED`, PostgreSQL `parcels_before_update()` will reject it unless `status_transitions` / `status_roles` allows it or Manager/Collector stages match! |
| `Admin/Manager/CollectorNotificationsScreen` | List & Clear Notifications | `notifications` | **Serializer Gap:** Needs `target_role`, `created_at`, `parcel_tracking_id`. |

---

## 3. PostgreSQL Table Audit (`Peramman Local → parcel`)

### Tables Actively Used (21 tables)
`roles`, `offices`, `office_tracking_counters`, `hubs`, `users`, `password_reset_otps`, `notifications`, `system_settings`, `receivers`, `crackers_shops`, `parcel_categories`, `product_types`, `pricing_configs`, `rate_slabs`, `parcel_statuses`, `status_roles`, `status_transitions`, `parcels`, `parcel_status_history`, `message_templates`, `audit_log`.

### Tables Currently Unused by Mobile App (9 tables)
- `permissions`, `role_permissions` (auth uses `roles` directly)
- `refresh_tokens` (auth uses 7-day signed Bearer tokens)
- `device_tokens` (reserved for Firebase Cloud Messaging push alerts)
- `collection_records` (shop pickup handoff log)
- `parcel_charge_corrections` (Admin post-booking charge edits)
- `dispatch_trips`, `dispatch_parcels` (vehicle trip batching)
- `notification_logs` (SMS/WhatsApp gateway logs)

---

## 4. Proposed Changes (Awaiting Your Confirmation)

1. **Fix all `backend/main.py` serializers to emit `snake_case` keys matching `models.dart`** (and keep `camelCase` aliases where needed so nothing breaks).
2. **Add missing columns to `Peramman Local → parcel` (nons
   - `offices`: add `phone`, `email`, `city`, `pincode`, `operating_hours`
   - `hubs`: add `location`
   - `pricing_configs` / `system_settings`: store `collection_charge`, `max_weight_kg`, `max_dimensions_cm`
   - `message_templates`: add `trigger_events`
3. **Align `status_transitions` / `status_roles` for Collector QR scanning:** Allow `ASSIGNED -> COLLECTED` and `COLLECTED -> DISPATCHED` for `COLLECTOR` (or auto-step through `PACKED`) so Collector QR scans don't get blocked by `ADMIN`-only `PACKED`.
4. **Make remaining `AppState` mutations (`shop`, `hub`, `pricing`, `messages`, `deleteUser`) await the backend** and show real errors instead of failing silently.
5. **Unwanted Tables:** Confirm whether to **keep** the 9 unused tables (`dispatch_trips`, `collection_records`, `device_tokens`, etc.) for the separate React/Vue web team & Phase 2, or **drop** them.
