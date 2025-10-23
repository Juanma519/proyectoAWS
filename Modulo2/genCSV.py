import pandas as pd

# Bonificaciones
data = {
    "bonificacion": [-1,0,1,2],
    "razon": ['NoAplicaBonificacion','NoCumplioExpectativas', 'CumplioExpectativas','SobrepasoExpectativas'],
    "porcentaje" : [1.0,1.0,1.15,1.30]
}

df = pd.DataFrame(data)
print(df)

df.to_csv('csv/bonificaciones.csv')

# Impuestos
irpf_franjas = [
    {"Desde (UYU)": 0, "Hasta (UYU)": 46032, "Tasa (%)": 0},
    {"Desde (UYU)": 46033, "Hasta (UYU)": 65760, "Tasa (%)": 10},
    {"Desde (UYU)": 65761, "Hasta (UYU)": 98640, "Tasa (%)": 15},
    {"Desde (UYU)": 98641, "Hasta (UYU)": 197280, "Tasa (%)": 24},
    {"Desde (UYU)": 197281, "Hasta (UYU)": 328800, "Tasa (%)": 25},
    {"Desde (UYU)": 328801, "Hasta (UYU)": 493200, "Tasa (%)": 27},
    {"Desde (UYU)": 493201, "Hasta (UYU)": 756240, "Tasa (%)": 31},
    {"Desde (UYU)": 756241, "Hasta (UYU)": None, "Tasa (%)": 36},
]

# BPS aportes trabajadores (% sobre salario bruto)
bps = [
    {"Concepto": "BPS", "Tasa (%)": 15}
]

# Crear DataFrames
df_irpf = pd.DataFrame(irpf_franjas)
df_bps = pd.DataFrame(bps)

# Guardar CSVs separados
df_irpf.to_csv("csv/franjas_irpf.csv", index=False)
df_bps.to_csv("csv/bps_trabajador.csv", index=False)

print("CSV de IRPF y BPS generados exitosamente.")
