import pandas as pd


data = {
    "bonificacion": [-1,0,1,2],
    "razon": ['NoAplicaBonificacion','NoCumplioExpectativas', 'CumplioExpectativas','SobrepasoExpectativas'],
    "porcentaje" : [1.0,1.0,1.15,1.30]
}

df = pd.DataFrame(data)
print(df)

df.to_csv('bonificaciones.csv')