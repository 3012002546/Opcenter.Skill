        function dateValue(value, required, original) {
            if (!required && (value == null || value === '')) { return null; }
            var date = new Date(value);
            if (value == null || isNaN(date.getTime())) { throw new Error(text('Invalid')); }
            // Unchanged OP timestamps retain their original offset and fractional seconds.
            if (original && new Date(original).getTime() === date.getTime()) { return original; }
            return date.toISOString();
        }
