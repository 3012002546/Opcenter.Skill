        function integerValue(value, required) {
            if (!required && (value == null || value === '')) { return null; }
            var number = Number(value);
            if (value == null || !String(value).trim() || (number | 0) !== number) {
                throw new Error(text('Invalid'));
            }
            return number;
        }
