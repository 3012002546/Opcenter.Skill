(function () {
    'use strict';
    angular.module('@@MODULE@@').config(ListScreenRouteConfig);

    ListScreenController.$inject = ['@@SERVICE@@', '$state', '$translate', '$scope'];
    function ListScreenController(dataService, $state, $translate, $scope) {
        var self = this, rootstate = '@@STATE@@', moduleKey = '@@KEY@@';
        activate();

        function activate() {
            init();
            initGridOptions();
            $scope.$on(moduleKey + '.changed', function () {
                onGridItemSelectionChanged([]);
                self.viewerOptions.refresh();
            });
        }

        function init() {
            self.viewerData = [];
            onGridItemSelectionChanged([]);
            self.addButtonHandler = addButtonHandler;
            self.editButtonHandler = editButtonHandler;
            self.selectButtonHandler = selectButtonHandler;
            self.deleteButtonHandler = deleteButtonHandler;
        }

        function initGridOptions() {
            var columns = [
                @@GRID_COLUMNS@@
            ];
            self.viewerOptions = {
                containerID: 'itemlist',
                selectionMode: 'single',
                viewOptions: 'g',
                userPrefId: moduleKey,
                filterBarOptions: 'sqgf',
                filterFields: [
                    @@GRID_FILTERS@@
                ],
                quickSearchOptions: { enabled: true, field: '@@SEARCH@@', placeholderText: $translate.instant(moduleKey + '.Search') },
                sortInfo: { field: '@@SEARCH@@', direction: 'asc', fields: columns },
                gridConfig: { columnDefs: columns },
                onSelectionChangeCallback: onGridItemSelectionChanged,
                serverDataOptions: {
                    dataService: initGridData(),
                    appName: '@@APP@@',
                    dataEntity: '@@ENTITY@@',
                    optionsString: ''
                },
                pagingOptions: { pageSize: 25 }
            };
        }

        function optionCellTemplate(field, values) {
            return '<div class="ngCellText">' + values.map(function (value, index) {
                var test = angular.isString(value) ? "'" + value + "'" : String(value);
                return '<span ng-if="row.entity.' + field + ' === ' + test + '">{{\'' +
                    moduleKey + '.' + field + 'Option' + index + '\' | translate}}</span>';
            }).join('') + '</div>';
        }

        function initGridData() {
            return { findAll: findAll };

            function findAll(opt) {
                self.error = '';
                return dataService.getAll(opt.options).then(function (result) {
                    if (!result || result.succeeded === false || !Array.isArray(result.value)) {
                        return onReadError();
                    }
                    return result;
                }, onReadError);
            }

            function onReadError() {
                self.error = $translate.instant(moduleKey + '.ReadError');
                throw new Error(self.error);
            }
        }
        function onGridItemSelectionChanged(items) {
            self.selectedItem = items && items[0];
            self.isButtonVisible = !!self.selectedItem;
            self.canDelete = !!(self.selectedItem && self.selectedItem.@@ENABLED@@);
        }
        function addButtonHandler() { $state.go(rootstate + '.add'); }
        function editButtonHandler() { open('.edit', false); }
        function selectButtonHandler() { open('.select', false); }
        function deleteButtonHandler() { if (self.canDelete) { open('.edit', true); } }
        function open(action, disable) {
            if (!self.selectedItem) { return; }
            var params = { id: self.selectedItem.Id, selectedItem: self.selectedItem };
            if (action === '.edit') { params.disable = disable; }
            $state.go(rootstate + action, params);
        }
    }

    ListScreenRouteConfig.$inject = ['$stateProvider'];
    function ListScreenRouteConfig($stateProvider) {
        var screenStateName = '@@STATE@@';
        var moduleFolder = '@@FOLDER@@';
        var state = {
            name: screenStateName,
            url: '/@@URL@@',
            views: {
                'Canvas@': {
                    templateUrl: moduleFolder + '/@@SCREEN@@-list.html',
                    controller: ListScreenController,
                    controllerAs: 'vm'
                }
            },
            data: { title: '@@KEY@@.Title' }
        };
        $stateProvider.state(state);
    }
}());
