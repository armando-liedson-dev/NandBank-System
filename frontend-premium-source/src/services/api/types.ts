export type GatewayRole =
  "client" | "regional_manager" | "global_manager" | "branch_manager" | "teller";

export interface GatewayUser {
  id: string;
  name: string;
  email: string;
  role: GatewayRole;
  region?: string | null;
  branch?: string | null;
}

export interface GatewayAccount {
  id: string;
  region: string;
  branch: string;
  currency: string;
  balance?: string | null;
  balance_minor?: number | null;
  status?: string;
}

export interface GatewayMe {
  user: GatewayUser;
  accounts: GatewayAccount[];
}

/** Filiais reais divulgadas pelo Gateway em GET /api/config. */
export interface GatewayBranch {
  code: string;
  country: string;
  city: string;
  suggested_currency: string;
}

export interface GatewayRegion {
  code: string;
  name: string;
  branches: GatewayBranch[];
}

export interface GatewayConfig {
  name?: string;
  currencies?: string[];
  regions?: GatewayRegion[];
  notice?: string;
}

export interface LoginResult {
  access_token: string;
  token_type: "bearer" | string;
  role: GatewayRole;
  name: string;
}

export interface GatewayTransfer {
  id: string;
  source_id: string;
  destination_id: string;
  source_region?: string;
  dest_region?: string;
  source_currency: string;
  dest_currency: string;
  amount_minor?: number;
  amount?: string;
  fee_minor?: number;
  fee?: string;
  credit_minor?: number;
  credited?: string;
  status: string;
  created_at?: string;
  rate_text?: string;
}

export interface GatewayCard {
  id: string;
  status: "REQUESTED" | "ACTIVE" | "FROZEN" | "REJECTED" | string;
  last4?: string | null;
  holder_name?: string | null;
  currency?: string;
  branch?: string;
  account_id?: string;
  created_at?: string;
}

export interface GatewayStats {
  clients: number;
  transfers: Record<string, number>;
  operations: Record<string, number>;
  regions: number;
}

export interface GatewayNode {
  code?: string;
  region?: string;
  region_name?: string;
  name?: string;
  primary_up?: boolean | null;
  standby_up?: boolean | null;
  service_available?: boolean | null;
  last_event?: string | null;
  event_at?: string | null;
  primary_status?: string;
  standby_status?: string;
  primary_name?: string;
  standby_name?: string;
}

export interface GatewayNodeActions {
  agent_online: boolean;
  jobs: Array<{
    id: string;
    region: string;
    action: string;
    status: string;
    reason: string;
    result?: string;
    created_at?: string;
    updated_at?: string;
  }>;
}

export interface GatewayQuote {
  source_currency: string;
  destination_currency: string;
  amount_minor: number;
  fee_minor: number;
  total_debit_minor: number;
  credit_minor: number;
  rate: string;
  source_amount: string;
  fee: string;
  total_debit: string;
  recipient_amount: string;
  fx_source: string;
  updated_at: string;
  notice: string;
}

export interface GatewayErrorPayload {
  detail?: string | { message?: string };
  message?: string;
}
export type CustomerState = "ACTIVE" | "SUSPENDED" | "SUSPECT" | "EXPIRED";
export interface GatewayCustomer {
  regions?: string[] | null;
  id: string;
  name: string;
  email: string;
  region: string | null;
  branch: string | null;
  status: CustomerState;
  status_reason: string;
  status_changed_at?: string | null;
  account_count: number;
  created_at: string;
}
export interface GatewayCustomerActivity {
  customer: GatewayCustomer;
  accounts: Array<{
    id: string;
    region: string;
    branch: string;
    currency: string;
    created_at: string;
  }>;
  operations: Array<{
    id: string;
    operation_type: string;
    amount_minor: number;
    account_id: string;
    status: string;
    created_at: string;
  }>;
  transfers: Array<{
    id: string;
    source_id: string;
    destination_id: string;
    amount_minor: number;
    source_currency: string;
    status: string;
    created_at: string;
  }>;
  cards: Array<{
    id: string;
    account_id: string;
    last4: string;
    status: string;
    created_at: string;
  }>;
}

export interface GatewayIntercontinentalCandidate {
  region: string;
  name: string;
  ready: boolean;
  reason: string;
  database?: string;
  pending_tables?: number;
  subscription_enabled?: boolean;
  two_phase_state?: string;
  replication_active?: boolean;
  last_replication_at?: string | null;
  accounts?: number;
  ledger_entries?: number;
  balance_total_minor?: number;
}
export interface GatewayIntercontinentalRoute {
  data_region: string;
  active_region: string;
  db_host: string;
  db_name: string;
  epoch: number;
  state: "LOCAL" | "FAILOVER" | "RECOVERING" | string;
  updated_at?: string;
  origin_ready?: boolean;
  recovery_busy?: boolean;
  recovery_stage?: string | null;
  candidates: GatewayIntercontinentalCandidate[];
}
export interface GatewayIntercontinentalStatus {
  routes: GatewayIntercontinentalRoute[];
  replication_model: string;
}
