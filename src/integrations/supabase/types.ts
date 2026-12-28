export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.18"
  }
  public: {
    Tables: {
      admins_fixos: {
        Row: {
          email: string
        }
        ComputedFields: never
        Insert: {
          email: string
        }
        Update: {
          email?: string
        }
        Relationships: []
      }
      cobrancas: {
        Row: {
          criado_em: string
          criado_por: string | null
          dados: NonNullable<Json>
          id: number
        }
        ComputedFields: never
        Insert: {
          criado_em?: string
          criado_por?: string | null
          dados: NonNullable<Json>
          id: number
        }
        Update: {
          criado_em?: string
          criado_por?: string | null
          dados?: NonNullable<Json>
          id?: number
        }
        Relationships: []
      }
      perfis: {
        Row: {
          cargo: string | null
          cliente: string | null
          criado_em: string
          email: string
          extra: string | null
          funcoes: string[]
          id: string
          nivel: string | null
          nome: string
          papel: string
          setor: string | null
          status: string
          verticais: string[]
          whatsapp: string | null
        }
        ComputedFields: never
        Insert: {
          cargo?: string | null
          cliente?: string | null
          criado_em?: string
          email: string
          extra?: string | null
          funcoes?: string[]
          id: string
          nivel?: string | null
          nome: string
          papel?: string
          setor?: string | null
          status?: string
          verticais?: string[]
          whatsapp?: string | null
        }
        Update: {
          cargo?: string | null
          cliente?: string | null
          criado_em?: string
          email?: string
          extra?: string | null
          funcoes?: string[]
          id?: string
          nivel?: string | null
          nome?: string
          papel?: string
          setor?: string | null
          status?: string
          verticais?: string[]
          whatsapp?: string | null
        }
        Relationships: []
      }
      registros: {
        Row: {
          atualizado_em: string
          atualizado_por: string | null
          cliente_id: number
          colecao: string
          dados: NonNullable<Json>
          id: number
        }
        ComputedFields: never
        Insert: {
          atualizado_em?: string
          atualizado_por?: string | null
          cliente_id: number
          colecao: string
          dados: NonNullable<Json>
          id: number
        }
        Update: {
          atualizado_em?: string
          atualizado_por?: string | null
          cliente_id?: number
          colecao?: string
          dados?: NonNullable<Json>
          id?: number
        }
        Relationships: []
      }
      responsaveis: {
        Row: {
          contato: string | null
          criado_em: string
          funcao: string | null
          id: number
          nome: string
        }
        ComputedFields: never
        Insert: {
          contato?: string | null
          criado_em?: string
          funcao?: string | null
          id: number
          nome: string
        }
        Update: {
          contato?: string | null
          criado_em?: string
          funcao?: string | null
          id?: number
          nome?: string
        }
        Relationships: []
      }
      v2_automacao: {
        Row: {
          chave: string
          criado_em: string
          id: string
          trocado_em: string | null
        }
        ComputedFields: never
        Insert: {
          chave: string
          criado_em?: string
          id: string
          trocado_em?: string | null
        }
        Update: {
          chave?: string
          criado_em?: string
          id?: string
          trocado_em?: string | null
        }
        Relationships: []
      }
      v2_avisos: {
        Row: {
          ativ: string | null
          avulsa: string | null
          criado_em: string
          de: string | null
          id: string
          lido_em: string | null
          para: string
          proj: string | null
          texto: string | null
          tipo: string
          titulo: string
        }
        ComputedFields: never
        Insert: {
          ativ?: string | null
          avulsa?: string | null
          criado_em?: string
          de?: string | null
          id?: string
          lido_em?: string | null
          para: string
          proj?: string | null
          texto?: string | null
          tipo: string
          titulo: string
        }
        Update: {
          ativ?: string | null
          avulsa?: string | null
          criado_em?: string
          de?: string | null
          id?: string
          lido_em?: string | null
          para?: string
          proj?: string | null
          texto?: string | null
          tipo?: string
          titulo?: string
        }
        Relationships: [
          {
            foreignKeyName: "v2_avisos_avulsa_fkey"
            columns: ["avulsa"]
            isOneToOne: false
            referencedRelation: "v2_avulsas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "v2_avisos_de_fkey"
            columns: ["de"]
            isOneToOne: false
            referencedRelation: "perfis"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "v2_avisos_para_fkey"
            columns: ["para"]
            isOneToOne: false
            referencedRelation: "perfis"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "v2_avisos_proj_fkey"
            columns: ["proj"]
            isOneToOne: false
            referencedRelation: "v2_projetos"
            referencedColumns: ["id"]
          },
        ]
      }
      v2_avulsas: {
        Row: {
          criado_em: string
          criado_por: string | null
          dados: NonNullable<Json>
          id: string
          resp: string
        }
        ComputedFields: never
        Insert: {
          criado_em?: string
          criado_por?: string | null
          dados?: NonNullable<Json>
          id?: string
          resp: string
        }
        Update: {
          criado_em?: string
          criado_por?: string | null
          dados?: NonNullable<Json>
          id?: string
          resp?: string
        }
        Relationships: [
          {
            foreignKeyName: "v2_avulsas_resp_fkey"
            columns: ["resp"]
            isOneToOne: false
            referencedRelation: "perfis"
            referencedColumns: ["id"]
          },
        ]
      }
      v2_conversa: {
        Row: {
          ativ: string
          autor: string
          avulsa: string | null
          criado_em: string
          id: string
          mencoes: string[]
          proj: string | null
          texto: string
        }
        ComputedFields: never
        Insert: {
          ativ: string
          autor?: string
          avulsa?: string | null
          criado_em?: string
          id?: string
          mencoes?: string[]
          proj?: string | null
          texto: string
        }
        Update: {
          ativ?: string
          autor?: string
          avulsa?: string | null
          criado_em?: string
          id?: string
          mencoes?: string[]
          proj?: string | null
          texto?: string
        }
        Relationships: [
          {
            foreignKeyName: "v2_conversa_autor_fkey"
            columns: ["autor"]
            isOneToOne: false
            referencedRelation: "perfis"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "v2_conversa_avulsa_fkey"
            columns: ["avulsa"]
            isOneToOne: false
            referencedRelation: "v2_avulsas"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "v2_conversa_proj_fkey"
            columns: ["proj"]
            isOneToOne: false
            referencedRelation: "v2_projetos"
            referencedColumns: ["id"]
          },
        ]
      }
      v2_cultura: {
        Row: {
          atualizado_em: string
          atualizado_por: string | null
          dados: NonNullable<Json>
          icone: string | null
          id: string
          ordem: number
          pai: string | null
          tipo: string
          titulo: string
        }
        ComputedFields: never
        Insert: {
          atualizado_em?: string
          atualizado_por?: string | null
          dados?: NonNullable<Json>
          icone?: string | null
          id: string
          ordem?: number
          pai?: string | null
          tipo: string
          titulo?: string
        }
        Update: {
          atualizado_em?: string
          atualizado_por?: string | null
          dados?: NonNullable<Json>
          icone?: string | null
          id?: string
          ordem?: number
          pai?: string | null
          tipo?: string
          titulo?: string
        }
        Relationships: [
          {
            foreignKeyName: "v2_cultura_pai_fkey"
            columns: ["pai"]
            isOneToOne: false
            referencedRelation: "v2_cultura"
            referencedColumns: ["id"]
          },
        ]
      }
      v2_etapas_padrao: {
        Row: {
          criado_em: string
          criado_por: string | null
          dados: NonNullable<Json>
          id: string
        }
        ComputedFields: never
        Insert: {
          criado_em?: string
          criado_por?: string | null
          dados?: NonNullable<Json>
          id?: string
        }
        Update: {
          criado_em?: string
          criado_por?: string | null
          dados?: NonNullable<Json>
          id?: string
        }
        Relationships: [
          {
            foreignKeyName: "v2_etapas_padrao_criado_por_fkey"
            columns: ["criado_por"]
            isOneToOne: false
            referencedRelation: "perfis"
            referencedColumns: ["id"]
          },
        ]
      }
      v2_indicadores: {
        Row: {
          atualizado_em: string
          atualizado_por: string | null
          faturamento: number | null
          fonte: string | null
          id: string
          investimento: number | null
          leads: number | null
          mes: string
          meta: number | null
          obs: string | null
          projeto_id: string
          recorrencia: number | null
          ticket_medio: number | null
          vendas: number | null
        }
        ComputedFields: never
        Insert: {
          atualizado_em?: string
          atualizado_por?: string | null
          faturamento?: number | null
          fonte?: string | null
          id?: string
          investimento?: number | null
          leads?: number | null
          mes: string
          meta?: number | null
          obs?: string | null
          projeto_id: string
          recorrencia?: number | null
          ticket_medio?: number | null
          vendas?: number | null
        }
        Update: {
          atualizado_em?: string
          atualizado_por?: string | null
          faturamento?: number | null
          fonte?: string | null
          id?: string
          investimento?: number | null
          leads?: number | null
          mes?: string
          meta?: number | null
          obs?: string | null
          projeto_id?: string
          recorrencia?: number | null
          ticket_medio?: number | null
          vendas?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "v2_indicadores_projeto_id_fkey"
            columns: ["projeto_id"]
            isOneToOne: false
            referencedRelation: "v2_projetos"
            referencedColumns: ["id"]
          },
        ]
      }
      v2_modelos: {
        Row: {
          criado_em: string
          criado_por: string | null
          dados: NonNullable<Json>
          id: string
        }
        ComputedFields: never
        Insert: {
          criado_em?: string
          criado_por?: string | null
          dados: NonNullable<Json>
          id: string
        }
        Update: {
          criado_em?: string
          criado_por?: string | null
          dados?: NonNullable<Json>
          id?: string
        }
        Relationships: []
      }
      v2_pa_links: {
        Row: {
          criado_em: string
          criado_por: string | null
          projeto_id: string
          token: string
        }
        ComputedFields: never
        Insert: {
          criado_em?: string
          criado_por?: string | null
          projeto_id: string
          token: string
        }
        Update: {
          criado_em?: string
          criado_por?: string | null
          projeto_id?: string
          token?: string
        }
        Relationships: [
          {
            foreignKeyName: "v2_pa_links_projeto_id_fkey"
            columns: ["projeto_id"]
            isOneToOne: true
            referencedRelation: "v2_projetos"
            referencedColumns: ["id"]
          },
        ]
      }
      v2_projetos: {
        Row: {
          atualizado_em: string
          atualizado_por: string | null
          cliente: string
          criado_em: string
          criado_por: string | null
          dados: NonNullable<Json>
          gestor: string | null
          id: string
          membros: string[]
          status: string
          versao: number
          vertical: string
        }
        ComputedFields: never
        Insert: {
          atualizado_em?: string
          atualizado_por?: string | null
          cliente: string
          criado_em?: string
          criado_por?: string | null
          dados?: NonNullable<Json>
          gestor?: string | null
          id?: string
          membros?: string[]
          status?: string
          versao?: number
          vertical: string
        }
        Update: {
          atualizado_em?: string
          atualizado_por?: string | null
          cliente?: string
          criado_em?: string
          criado_por?: string | null
          dados?: NonNullable<Json>
          gestor?: string | null
          id?: string
          membros?: string[]
          status?: string
          versao?: number
          vertical?: string
        }
        Relationships: [
          {
            foreignKeyName: "v2_projetos_gestor_fkey"
            columns: ["gestor"]
            isOneToOne: false
            referencedRelation: "perfis"
            referencedColumns: ["id"]
          },
        ]
      }
      v2_rotinas: {
        Row: {
          chave: string
          em: string
          feito: boolean
          por: string | null
        }
        ComputedFields: never
        Insert: {
          chave: string
          em?: string
          feito?: boolean
          por?: string | null
        }
        Update: {
          chave?: string
          em?: string
          feito?: boolean
          por?: string | null
        }
        Relationships: []
      }
      v2_vendas: {
        Row: {
          atualizado_em: string
          cliente: string
          criado_em: string
          criado_por: string | null
          dados: NonNullable<Json>
          id: string
        }
        ComputedFields: never
        Insert: {
          atualizado_em?: string
          cliente: string
          criado_em?: string
          criado_por?: string | null
          dados?: NonNullable<Json>
          id?: string
        }
        Update: {
          atualizado_em?: string
          cliente?: string
          criado_em?: string
          criado_por?: string | null
          dados?: NonNullable<Json>
          id?: string
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      eh_admin: { Args: Record<PropertyKey, never>; Returns: boolean }
      eh_membro: { Args: Record<PropertyKey, never>; Returns: boolean }
      meu_nome: { Args: Record<PropertyKey, never>; Returns: string }
      meu_status: { Args: Record<PropertyKey, never>; Returns: string }
      pode_ver_cliente: { Args: { cid: number }; Returns: boolean }
      portal_cliente: { Args: { tok: string }; Returns: Json }
      sou_responsavel_no_projeto: { Args: { pid: number }; Returns: boolean }
      v2_acao: {
        Args: { p_acao: string; p_ativ?: string; p_dados?: Json; p_id: string }
        Returns: Json
      }
      v2_aceite_por: { Args: { p_id: string; p_pessoa: string }; Returns: Json }
      v2_admin: { Args: Record<PropertyKey, never>; Returns: boolean }
      v2_arquivo_av: { Args: { caminho: string }; Returns: boolean }
      v2_arquivo_proj: { Args: { caminho: string }; Returns: boolean }
      v2_arr: { Args: { j: Json }; Returns: Json }
      v2_at_entrega: { Args: { aid: string; d: Json }; Returns: boolean }
      v2_auto_chave: { Args: Record<PropertyKey, never>; Returns: string }
      v2_auto_dados: { Args: { p_chave: string }; Returns: Json }
      v2_auto_trocar_chave: {
        Args: Record<PropertyKey, never>
        Returns: string
      }
      v2_cliente_do_lider: { Args: { cli: string }; Returns: boolean }
      v2_comercial: { Args: Record<PropertyKey, never>; Returns: boolean }
      v2_do_time: { Args: { u: string }; Returns: boolean }
      v2_edita: { Args: { pg: string; pv: string }; Returns: boolean }
      v2_eu_cliente: { Args: Record<PropertyKey, never>; Returns: string }
      v2_eu_nivel: { Args: Record<PropertyKey, never>; Returns: string }
      v2_eu_verticais: { Args: Record<PropertyKey, never>; Returns: string[] }
      v2_garantir_perfil: { Args: Record<PropertyKey, never>; Returns: string }
      v2_lidera_projeto: { Args: { pid: string }; Returns: boolean }
      v2_pa_abrir: { Args: { p_token: string }; Returns: Json }
      v2_pa_gravar: {
        Args: { p_enviar: boolean; p_id: string; p_pa: Json; p_por: string }
        Returns: {
          atualizado_em: string
          atualizado_por: string | null
          cliente: string
          criado_em: string
          criado_por: string | null
          dados: NonNullable<Json>
          gestor: string | null
          id: string
          membros: string[]
          status: string
          versao: number
          vertical: string
        }
        SetofOptions: {
          from: "*"
          to: "v2_projetos"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      v2_pa_link: { Args: { p_id: string; p_novo?: boolean }; Returns: string }
      v2_pa_pode: { Args: { pid: string }; Returns: boolean }
      v2_pa_salvar: {
        Args: { p_enviar?: boolean; p_pa: Json; p_token: string }
        Returns: Json
      }
      v2_pa_time: { Args: { p_id: string; p_pa: Json }; Returns: Json }
      v2_portal: { Args: Record<PropertyKey, never>; Returns: Json }
      v2_sincronizar_cadastros: {
        Args: Record<PropertyKey, never>
        Returns: number
      }
      v2_time: { Args: Record<PropertyKey, never>; Returns: boolean }
      v2_venda_lider: { Args: { d: Json }; Returns: boolean }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
