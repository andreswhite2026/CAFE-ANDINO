"""
Script de Automatización para Ejecución en Snowflake (Standard Edition)
Plataforma de Datos Café Andino
======================================================================
"""

import os
import sys
import getpass
import re

def verificar_instalacion():
    try:
        import snowflake.connector
        return True
    except ImportError:
        print("[!] snowflake-connector-python no está instalado.")
        print("    Instalando automáticamente mediante pip...")
        import subprocess
        subprocess.check_call([sys.executable, "-m", "pip", "install", "snowflake-connector-python"])
        print("[✓] snowflake-connector-python instalado exitosamente.\n")
        return True

def obtener_credenciales():
    print("-" * 65)
    print("CONFIGURACIÓN DE CONEXIÓN A SNOWFLAKE")
    print("-" * 65)
    
    default_acc = os.environ.get("SNOWFLAKE_ACCOUNT", "tccgtlh-vi07345")
    default_usr = os.environ.get("SNOWFLAKE_USER", "andresblancocenteno2@gmail.com")
    default_rol = os.environ.get("SNOWFLAKE_ROLE", "ACCOUNTADMIN")
    
    acc_input = input(f"1. Account Identifier [{default_acc}]: ").strip()
    account = acc_input or default_acc
    if "https://" in account:
        account = account.replace("https://", "").split(".snowflakecomputing.com")[0].split("/")[0]
        
    usr_input = input(f"2. Usuario / Correo [{default_usr}]: ").strip()
    user = usr_input or default_usr
    
    password = os.environ.get("SNOWFLAKE_PASSWORD")
    if not password:
        password = getpass.getpass("3. Contraseña: ").strip()
    
    rol_input = input(f"4. Rol [{default_rol}]: ").strip()
    role = rol_input or default_rol
    
    return account, user, password, role

def conectar_snowflake(account, user, password, role):
    import snowflake.connector
    print(f"\n[*] Conectando a Snowflake ({account}) con usuario {user}...")
    ctx = snowflake.connector.connect(
        account=account,
        user=user,
        password=password,
        role=role,
        autocommit=True
    )
    print("[✓] Conexión establecida exitosamente.")
    return ctx

def asegurar_stages_y_archivos(cursor):
    base_dir = os.path.dirname(os.path.abspath(__file__))
    cursor.execute("USE DATABASE CAFE_ANDINO;")
    cursor.execute("USE SCHEMA RAW;")
    
    cursor.execute("CREATE OR REPLACE FILE FORMAT RAW.FF_CSV TYPE = 'CSV' FIELD_DELIMITER = ',' SKIP_HEADER = 1;")
    cursor.execute("CREATE OR REPLACE FILE FORMAT RAW.FF_JSON TYPE = 'JSON';")
    
    cursor.execute("CREATE STAGE IF NOT EXISTS RAW.STG_VENTAS FILE_FORMAT = RAW.FF_CSV;")
    cursor.execute("CREATE STAGE IF NOT EXISTS RAW.STG_CLIENTES FILE_FORMAT = RAW.FF_CSV;")
    cursor.execute("CREATE STAGE IF NOT EXISTS RAW.STG_PEDIDOS FILE_FORMAT = RAW.FF_JSON;")
    cursor.execute("CREATE STAGE IF NOT EXISTS RAW.STG_PEDIDOS_PIPE FILE_FORMAT = RAW.FF_JSON;")
    
    archivos = [
        ("ventas_1.csv", "@RAW.STG_VENTAS"),
        ("ventas_2.csv", "@RAW.STG_VENTAS"),
        ("ventas_3.csv", "@RAW.STG_VENTAS"),
        ("clientes.csv", "@RAW.STG_CLIENTES"),
        ("pedidos_1.json", "@RAW.STG_PEDIDOS"),
        ("pedidos_2.json", "@RAW.STG_PEDIDOS"),
        ("pedidos_3.json", "@RAW.STG_PEDIDOS_PIPE"),
    ]
    
    print("\n" + "=" * 65)
    print("SINCRONIZANDO ARCHIVOS LOCALES EN STAGES")
    print("=" * 65)
    for archivo, stage in archivos:
        path = os.path.join(base_dir, archivo).replace("\\", "/")
        if os.path.exists(path):
            put_sql = f"PUT 'file://{path}' {stage} AUTO_COMPRESS=FALSE OVERWRITE=TRUE;"
            print(f"  -> Sincronizando {archivo} en {stage}...")
            try:
                cursor.execute(put_sql)
                print(f"     [✓] {archivo} listo en {stage}")
            except Exception as e:
                print(f"     [!] Nota en {archivo}: {e}")

def main():
    print("=" * 65)
    print("  EJECUTOR DE LA PLATAFORMA DE DATOS CAFÉ ANDINO")
    print("  (Snowflake Standard Edition)")
    print("=" * 65)
    verificar_instalacion()
    account, user, password, role = obtener_credenciales()
    conn = conectar_snowflake(account, user, password, role)
    cur = conn.cursor()
    asegurar_stages_y_archivos(cur)
    cur.close()
    conn.close()

if __name__ == "__main__":
    main()
