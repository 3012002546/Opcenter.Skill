        function decimalValue(value, required) {
            if (!required && (value == null || value === '')) { return null; }
            var raw = String(value).trim(), number = Number(raw);
            if (!/^-?\d{1,12}(\.\d{1,6})?$/.test(raw) || Math.abs(number) * 1000000 > 9007199254740991 ||
                Number(number.toFixed(6)) !== number) { throw new Error(text('Invalid')); }
            return number;
        }
