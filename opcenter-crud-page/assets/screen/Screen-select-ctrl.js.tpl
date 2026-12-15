(function () {
    'use strict';
    angular.module('@@MODULE@@').config(ViewScreenStateConfig);

    ViewScreenController.$inject = ['@@SERVICE@@', '$state', '$stateParams', 'common.base', '$scope', '$translate', '$q'];
    function ViewScreenController(dataService, $state, $stateParams, common, $scope, $translate, $q) {
        var self = this, sidePanelManager, moduleKey = '@@KEY@@';
        activate();

        function activate() {
            init();
            registerEvents();
            sidePanelManager.setTitle($translate.instant(moduleKey + '.View'));
            sidePanelManager.open('e');
        }

        function init() {
            sidePanelManager = common.services.sidePanel.service;
            self.cancel = cancel;
            self.busy = true;
            readOne({ Id: $stateParams.id }).then(function (row) {
                self.currentItem = {
                    @@DISPLAY_FIELDS@@
                };
                self.ready = true;
            }).catch(function () {
                self.error = text('ReadError');
            }).finally(function () { self.busy = false; });
        }

        function registerEvents() {
            $scope.$on('$destroy', function () { sidePanelManager.close(); });
        }

        function cancel() {
            $state.go('^');
        }

        function text(key) {
            return $translate.instant(moduleKey + '.' + key);
        }

@@READ_ONE@@

        function optionLabel(value, values, field) {
            var index = values.indexOf(value);
            return index < 0 ? value : text(field + 'Option' + index);
        }
    }

    ViewScreenStateConfig.$inject = ['$stateProvider'];
    function ViewScreenStateConfig($stateProvider) {
        var screenStateName = '@@STATE@@';
        var moduleFolder = '@@FOLDER@@';
        var state = {
            name: screenStateName + '.select',
            url: '/select/:id',
            views: {
                'property-area-container@': {
                    templateUrl: moduleFolder + '/@@SCREEN@@-select.html',
                    controller: ViewScreenController,
                    controllerAs: 'vm'
                }
            },
            params: { selectedItem: null },
            data: { title: '@@KEY@@.View' }
        };
        $stateProvider.state(state);
    }
}());
