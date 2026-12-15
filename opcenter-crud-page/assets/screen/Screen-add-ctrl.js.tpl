(function () {
    'use strict';
    angular.module('@@MODULE@@').config(AddScreenStateConfig);

    AddScreenController.$inject = ['@@SERVICE@@', '$state', 'common.base', '$scope', '$translate', '$q', 'common.widgets.notificationTile.globalService'];
    function AddScreenController(dataService, $state, common, $scope, $translate, $q, notifications) {
        var self = this, sidePanelManager, moduleKey = '@@KEY@@';
        activate();

        function activate() {
            init();
            registerEvents();
            sidePanelManager.setTitle($translate.instant(moduleKey + '.Add'));
            sidePanelManager.open('e');
        }

        function init() {
            sidePanelManager = common.services.sidePanel.service;
            self.cancel = cancel;
            self.validInputs = false;
            self.save = save;
            self.retry = retry;
            initOptions();
            self.currentItem = {
                @@DRAFT_FIELDS@@
            };
            self.ready = true;
        }

        function registerEvents() {
            $scope.$on('$destroy', function () { sidePanelManager.close(); });
            $scope.$on('sit-property-grid.validity-changed', function (event, params) {
                self.validInputs = params.validity;
            });
        }

        function cancel() {
            if (!self.busy) { $state.go('^'); }
        }

        function text(key) {
            return $translate.instant(moduleKey + '.' + key);
        }

@@READ_ONE@@

@@FORM@@

        function buildParams() {
            var item = self.currentItem;
            var reason = textValue(item.@@REASON@@, true).trim();
            return {
                @@PARAM_FIELDS@@
            };
        }

        function matchesWrite(row, params) {
            return row.@@SEARCH@@ === params.@@SEARCH@@ && row.@@ENABLED@@ === params.@@ENABLED@@;
        }

@@SAVE@@
    }

    AddScreenStateConfig.$inject = ['$stateProvider'];
    function AddScreenStateConfig($stateProvider) {
        var screenStateName = '@@STATE@@';
        var moduleFolder = '@@FOLDER@@';
        var state = {
            name: screenStateName + '.add',
            url: '/add',
            views: {
                'property-area-container@': {
                    templateUrl: moduleFolder + '/@@SCREEN@@-add.html',
                    controller: AddScreenController,
                    controllerAs: 'vm'
                }
            },
            data: { title: '@@KEY@@.Add' }
        };
        $stateProvider.state(state);
    }
}());
