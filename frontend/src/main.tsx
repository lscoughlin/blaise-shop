import * as React from 'react';
import * as ReactDOM from 'react-dom';
import { browserHistory as history } from 'react-router';
import './styles/less/petclinic.less';
import Root from './Root';

ReactDOM.render(<Root history={history}/>, document.getElementById('mount'));
