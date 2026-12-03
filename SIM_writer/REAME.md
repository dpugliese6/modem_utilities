# UICC/SIM Programming with Open Cells

## 1. Program overview

The Open Cells source package lets you read and write data on UICC/SIM cards. It targets Open Cells cards, but cards from other vendors also work for the parts that follow 3GPP standards.

## 2. Build

The source code (version 3.3) is in this `SIM_writer` folder. From inside the folder, build with:

```bash
cd SIM_writer
make
```

The build should complete without warnings.

## 3. Connecting the card

Put the SIM into the reader and plug the reader into a USB port.

![SIM inserted in the USB reader](https://open-cells.com/wp-content/uploads/2018/01/sim_inserted-221x300.jpg)

## 4. Usage

### Read basic card data

```bash
sudo ./program_uicc
```

### Read with full trace

Prints every data exchange with the UICC:

```bash
sudo DEBUG=y ./program_uicc
```

### List available parameters

```bash
sudo ./program_uicc --help
```

### Full programming example

Uses the IMSI, OPc and Ki from the Open Cells sample configuration files:

```bash
sudo ./program_uicc --adm 12345678 \
  --imsi 208920100001101 \
  --isdn 00000001 \
  --acc 0001 \
  --key 6874736969202073796d4b2079650a73 \
  --opc 504f20634f6320504f50206363500a4f \
  -spn "OpenCells01" \
  --authenticate \
  --noreadafter
```

