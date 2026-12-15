<div class="command-bar-side-panel">
    <button type="button" ng-click="vm.cancel()" class="btn side-panel-button" ng-disabled="vm.busy">{{'@@KEY@@.Cancel' | translate}}</button>
    <button type="button" ng-click="vm.save()" class="btn side-panel-button" ng-show="vm.ready && vm.validInputs && !vm.pending" ng-disabled="vm.busy">{{(vm.disable ? '@@KEY@@.Delete' : '@@KEY@@.Save') | translate}}</button>
    <button type="button" ng-click="vm.retry()" class="btn side-panel-button" ng-show="vm.pending" ng-disabled="vm.busy">{{'@@KEY@@.Retry' | translate}}</button>
</div>
<div class="side-panel-property-area-body" ng-attr-aria-busy="{{!!vm.busy}}">
    <p role="alert" class="admonition admonition-warning" ng-if="vm.error">{{vm.error}}</p>
    <p ng-if="vm.disable && vm.ready" class="admonition admonition-info">{{vm.currentItem.@@SEARCH@@}} · {{'@@KEY@@.Confirm' | translate}}</p>
    <sit-property-grid ng-if="vm.ready" sit-id="edit_form"
                       sit-layout="Vertical"
                       sit-type="Fluid"
                       sit-mode="edit"
                       sit-columns="1">
@@PROPERTIES@@
    </sit-property-grid>
</div>
