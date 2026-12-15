        function initOptions() {
            @@WIDGET_OPTIONS@@
        }

        function selectOptions(values) {
            return { 'sit-options': values, 'sit-to-display': 'name', 'sit-to-keep': 'id' };
        }

        function selectedOption(options, value) {
            return options['sit-options'].filter(function (option) { return option.value === value; })[0];
        }

        function optionValue(options, option, required) {
            if (!option && !required) { return null; }
            if (!option || !selectedOption(options, option.value)) { throw new Error(text('Invalid')); }
            return option.value;
        }

        function textValue(value, required) {
            if (value == null || value === '') {
                if (required) { throw new Error(text('Invalid')); }
                return null;
            }
            if (typeof value !== 'string' || value.length > 255 || (required && !value.trim())) {
                throw new Error(text('Invalid'));
            }
            return value;
        }
@@TYPE_HELPERS@@
